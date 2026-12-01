from datetime import datetime, timezone
from uuid import UUID

from fastapi import APIRouter, Depends, HTTPException, Response, status
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession
from sqlalchemy.orm import selectinload

from app.database import get_db
from app.dto import (
    SettlementTransferDto,
    TransferCreateRequest,
    TransferListResponse,
    TransferRemindRequest,
    TripBalancesResponse,
)
from app.models import SettlementTransfer, User
from app.security import get_current_user
from app.services.balances import calculate_trip_balances
from app.services.notifications import create_and_push_notification
from app.services.trip_access import load_trip_with_members, require_trip_member
from domain.enums import NotificationTargetType, NotificationType, TransferStatus

router = APIRouter(prefix="/trips/{trip_id}", tags=["Balances & Transfers"])


async def _load_transfer(db: AsyncSession, trip_id: UUID, transfer_id: UUID) -> SettlementTransfer:
    res = await db.execute(
        select(SettlementTransfer)
        .options(
            selectinload(SettlementTransfer.from_user),
            selectinload(SettlementTransfer.to_user),
        )
        .where(SettlementTransfer.id == transfer_id, SettlementTransfer.trip_id == trip_id)
    )
    transfer = res.scalar_one_or_none()
    if not transfer:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Перевод не найден")
    return transfer


@router.get("/balances", response_model=TripBalancesResponse)
async def get_trip_balances(
    trip_id: UUID,
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    trip = await load_trip_with_members(db, trip_id)
    require_trip_member(trip, current_user.id)
    return await calculate_trip_balances(db, trip)


@router.get("/transfers", response_model=TransferListResponse)
async def list_transfers(
    trip_id: UUID,
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    trip = await load_trip_with_members(db, trip_id)
    require_trip_member(trip, current_user.id)

    res = await db.execute(
        select(SettlementTransfer)
        .options(
            selectinload(SettlementTransfer.from_user),
            selectinload(SettlementTransfer.to_user),
        )
        .where(SettlementTransfer.trip_id == trip_id)
        .order_by(SettlementTransfer.created_at.desc())
    )
    return TransferListResponse(items=res.scalars().all())


@router.post("/transfers", response_model=SettlementTransferDto, status_code=status.HTTP_201_CREATED)
async def create_transfer(
    trip_id: UUID,
    body: TransferCreateRequest,
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    trip = await load_trip_with_members(db, trip_id)
    require_trip_member(trip, current_user.id, require_active=True)

    if body.to_user_id == current_user.id:
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail="Нельзя перевести самому себе")

    member_ids = {m.user_id for m in trip.members}
    if body.to_user_id not in member_ids:
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail="Получатель не участвует в поездке")

    if body.client_temp_id is not None:
        existing_res = await db.execute(
            select(SettlementTransfer)
            .options(
                selectinload(SettlementTransfer.from_user),
                selectinload(SettlementTransfer.to_user),
            )
            .where(SettlementTransfer.client_temp_id == body.client_temp_id)
        )
        existing = existing_res.scalar_one_or_none()
        if existing:
            return existing

    balances = await calculate_trip_balances(db, trip)
    suggested = next(
        (
            st
            for st in balances.suggested_transfers
            if st.from_user.id == current_user.id and st.to_user.id == body.to_user_id
        ),
        None,
    )
    if not suggested:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="Между вами и получателем нет активной задолженности",
        )
    if body.amount > suggested.amount:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail=f"Сумма перевода ({body.amount}) превышает ваш долг этому получателю ({suggested.amount})",
        )

    normalized_comment = body.comment.strip() if body.comment else None
    pending_res = await db.execute(
        select(SettlementTransfer).where(
            SettlementTransfer.trip_id == trip_id,
            SettlementTransfer.from_user_id == current_user.id,
            SettlementTransfer.to_user_id == body.to_user_id,
            SettlementTransfer.status == TransferStatus.MARKED_PAID,
        )
    )
    for pending in pending_res.scalars().all():
        pending_comment = pending.comment.strip() if pending.comment else None
        if pending_comment == normalized_comment:
            raise HTTPException(
                status_code=status.HTTP_409_CONFLICT,
                detail="Перевод по этому основанию уже ожидает подтверждения получателем",
            )

    transfer = SettlementTransfer(
        trip_id=trip_id,
        from_user_id=current_user.id,
        to_user_id=body.to_user_id,
        amount=body.amount,
        bank_hint=body.bank_hint,
        comment=body.comment,
        sticker=body.sticker,
        status=TransferStatus.MARKED_PAID,
        client_temp_id=body.client_temp_id,
    )
    db.add(transfer)
    await db.commit()

    created = await _load_transfer(db, trip_id, transfer.id)
    amount_rub = created.amount / 100
    await create_and_push_notification(
        db,
        user_id=created.to_user_id,
        trip_id=trip_id,
        actor_user_id=current_user.id,
        n_type=NotificationType.TRANSFER_MARKED,
        target_type=NotificationTargetType.TRANSFER,
        target_id=created.id,
        text=f"{current_user.name} отметил перевод {amount_rub:.2f} ₽ как выполненный",
    )
    return created


@router.post("/transfers/{transfer_id}/confirm", response_model=SettlementTransferDto)
async def confirm_transfer(
    trip_id: UUID,
    transfer_id: UUID,
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    trip = await load_trip_with_members(db, trip_id)
    require_trip_member(trip, current_user.id, require_active=True)

    transfer = await _load_transfer(db, trip_id, transfer_id)
    if transfer.to_user_id != current_user.id:
        raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="Подтвердить перевод может только получатель")
    if transfer.status != TransferStatus.MARKED_PAID:
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail="Перевод уже обработан")

    transfer.status = TransferStatus.CONFIRMED
    transfer.confirmed_at = datetime.now(timezone.utc)
    await db.commit()
    await db.refresh(transfer)

    amount_rub = transfer.amount / 100
    await create_and_push_notification(
        db,
        user_id=transfer.from_user_id,
        trip_id=trip_id,
        actor_user_id=current_user.id,
        n_type=NotificationType.TRANSFER_CONFIRMED,
        target_type=NotificationTargetType.TRANSFER,
        target_id=transfer.id,
        text=f"{current_user.name} подтвердил получение перевода {amount_rub:.2f} ₽",
    )
    return transfer


@router.post("/transfers/{transfer_id}/reject", response_model=SettlementTransferDto)
async def reject_transfer(
    trip_id: UUID,
    transfer_id: UUID,
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    trip = await load_trip_with_members(db, trip_id)
    require_trip_member(trip, current_user.id, require_active=True)

    transfer = await _load_transfer(db, trip_id, transfer_id)
    if transfer.to_user_id != current_user.id:
        raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="Отклонить перевод может только получатель")
    if transfer.status != TransferStatus.MARKED_PAID:
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail="Перевод уже обработан")

    transfer.status = TransferStatus.REJECTED
    await db.commit()
    await db.refresh(transfer)

    amount_rub = transfer.amount / 100
    await create_and_push_notification(
        db,
        user_id=transfer.from_user_id,
        trip_id=trip_id,
        actor_user_id=current_user.id,
        n_type=NotificationType.TRANSFER_REJECTED,
        target_type=NotificationTargetType.TRANSFER,
        target_id=transfer.id,
        text=f"{current_user.name} отклонил отметку о переводе {amount_rub:.2f} ₽",
    )
    return transfer


@router.post("/transfers/remind", status_code=status.HTTP_204_NO_CONTENT)
async def remind_debtor(
    trip_id: UUID,
    body: TransferRemindRequest,
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    trip = await load_trip_with_members(db, trip_id)
    require_trip_member(trip, current_user.id, require_active=True)

    member_ids = {m.user_id for m in trip.members}
    if body.debtor_user_id not in member_ids:
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail="Пользователь не участвует в поездке")

    amount_rub = body.amount / 100
    await create_and_push_notification(
        db,
        user_id=body.debtor_user_id,
        trip_id=trip_id,
        actor_user_id=current_user.id,
        n_type=NotificationType.TRANSFER_REMINDER,
        target_type=NotificationTargetType.TRIP,
        target_id=trip_id,
        text=f"{current_user.name} напоминает о переводе {amount_rub:.2f} ₽ по поездке «{trip.title}»",
    )
    return Response(status_code=status.HTTP_204_NO_CONTENT)
