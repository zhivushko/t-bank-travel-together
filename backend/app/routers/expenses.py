from datetime import datetime, timezone
from uuid import UUID

from fastapi import APIRouter, Depends, HTTPException, Response, status
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession
from sqlalchemy.orm import selectinload

from app.database import get_db
from app.dto import (
    DisputeCreateRequest,
    DisputeDto,
    DisputeUpdateRequest,
    ExpenseCreateRequest,
    ExpenseDetailDto,
    ExpenseDto,
    ExpenseListResponse,
    ExpenseShareDto,
    ExpenseShareInput,
    ExpenseUpdateRequest,
    UserDto,
)
from app.models import Dispute, Expense, ExpenseShare, PlanEvent, Trip, User
from app.security import get_current_user
from app.services.notifications import notify_trip_members
from app.services.trip_access import load_trip_with_members, require_trip_member
from domain.enums import (
    DisputeStatus,
    MemberRole,
    NotificationTargetType,
    NotificationType,
)

router = APIRouter(prefix="/trips/{trip_id}/expenses", tags=["Expenses & Disputes"])


def _validate_shares(trip: Trip, paid_by_user_id: UUID, total_amount: int, shares: list[ExpenseShareInput]) -> None:
    member_ids = {m.user_id for m in trip.members}
    if paid_by_user_id not in member_ids:
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail="Плательщик не является участником поездки")

    seen_users: set[UUID] = set()
    shares_sum = 0
    for share in shares:
        if share.user_id not in member_ids:
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail=f"Пользователь {share.user_id} не является участником поездки",
            )
        if share.user_id in seen_users:
            raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail="Дублирующийся участник в долях")
        seen_users.add(share.user_id)
        shares_sum += share.amount

    if shares_sum != total_amount:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail=f"Сумма долей ({shares_sum}) должна равняться общей сумме расхода ({total_amount})",
        )


def _to_expense_dto(exp: Expense) -> ExpenseDto:
    return ExpenseDto(
        id=exp.id,
        trip_id=exp.trip_id,
        plan_event_id=exp.plan_event_id,
        title=exp.title,
        amount=exp.amount,
        category=exp.category,
        paid_by=UserDto.model_validate(exp.paid_by),
        created_by_user_id=exp.created_by_user_id,
        split_type=exp.split_type,
        is_disputed=exp.is_disputed,
        receipt_url=exp.receipt_url,
        receipt_uploaded_at=exp.receipt_uploaded_at,
        expense_date=exp.expense_date,
        client_temp_id=exp.client_temp_id,
        shares=[
            ExpenseShareDto(
                id=s.id,
                user_id=s.user_id,
                user_name=s.user.name,
                amount=s.amount,
            )
            for s in exp.shares
        ],
        created_at=exp.created_at,
    )


def _to_expense_detail_dto(exp: Expense) -> ExpenseDetailDto:
    base = _to_expense_dto(exp)
    return ExpenseDetailDto(
        **base.model_dump(),
        disputes=[DisputeDto.model_validate(d) for d in exp.disputes],
    )


async def _load_expense(db: AsyncSession, trip_id: UUID, expense_id: UUID) -> Expense:
    res = await db.execute(
        select(Expense)
        .options(
            selectinload(Expense.paid_by),
            selectinload(Expense.shares).selectinload(ExpenseShare.user),
            selectinload(Expense.disputes).selectinload(Dispute.author),
        )
        .where(Expense.id == expense_id, Expense.trip_id == trip_id)
    )
    exp = res.scalar_one_or_none()
    if not exp:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Расход не найден")
    return exp


@router.get("/", response_model=ExpenseListResponse)
async def list_expenses(
    trip_id: UUID,
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    trip = await load_trip_with_members(db, trip_id)
    require_trip_member(trip, current_user.id)

    res = await db.execute(
        select(Expense)
        .options(
            selectinload(Expense.paid_by),
            selectinload(Expense.shares).selectinload(ExpenseShare.user),
        )
        .where(Expense.trip_id == trip_id)
        .order_by(Expense.expense_date.desc(), Expense.created_at.desc())
    )
    expenses = res.scalars().all()
    return ExpenseListResponse(items=[_to_expense_dto(e) for e in expenses])


@router.post("/", response_model=ExpenseDto, status_code=status.HTTP_201_CREATED)
async def create_expense(
    trip_id: UUID,
    body: ExpenseCreateRequest,
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    trip = await load_trip_with_members(db, trip_id)
    require_trip_member(trip, current_user.id, require_active=True)

    if body.client_temp_id is not None:
        existing_res = await db.execute(
            select(Expense)
            .options(
                selectinload(Expense.paid_by),
                selectinload(Expense.shares).selectinload(ExpenseShare.user),
            )
            .where(Expense.client_temp_id == body.client_temp_id)
        )
        existing = existing_res.scalar_one_or_none()
        if existing:
            return _to_expense_dto(existing)

    _validate_shares(trip, body.paid_by_user_id, body.amount, body.shares)

    if body.plan_event_id is not None:
        pe_res = await db.execute(
            select(PlanEvent).where(PlanEvent.id == body.plan_event_id, PlanEvent.trip_id == trip_id)
        )
        if not pe_res.scalar_one_or_none():
            raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail="Событие плана не найдено в этой поездке")

    expense = Expense(
        trip_id=trip_id,
        plan_event_id=body.plan_event_id,
        title=body.title,
        amount=body.amount,
        category=body.category,
        paid_by_user_id=body.paid_by_user_id,
        created_by_user_id=current_user.id,
        split_type=body.split_type,
        receipt_url=body.receipt_url,
        receipt_uploaded_at=datetime.now(timezone.utc) if body.receipt_url else None,
        expense_date=body.expense_date,
        client_temp_id=body.client_temp_id,
    )
    db.add(expense)
    await db.flush()

    for share in body.shares:
        db.add(ExpenseShare(expense_id=expense.id, user_id=share.user_id, amount=share.amount))

    await db.commit()
    created = await _load_expense(db, trip_id, expense.id)

    amount_rub = created.amount / 100
    await notify_trip_members(
        db,
        trip=trip,
        actor_user_id=current_user.id,
        n_type=NotificationType.EXPENSE_ADDED,
        target_type=NotificationTargetType.EXPENSE,
        target_id=created.id,
        text=f"{current_user.name} добавил расход «{created.title}» на {amount_rub:.2f} ₽",
    )

    return _to_expense_dto(created)


@router.get("/{expense_id}", response_model=ExpenseDetailDto)
async def get_expense(
    trip_id: UUID,
    expense_id: UUID,
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    trip = await load_trip_with_members(db, trip_id)
    require_trip_member(trip, current_user.id)
    exp = await _load_expense(db, trip_id, expense_id)
    return _to_expense_detail_dto(exp)


@router.patch("/{expense_id}", response_model=ExpenseDetailDto)
async def update_expense(
    trip_id: UUID,
    expense_id: UUID,
    body: ExpenseUpdateRequest,
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    trip = await load_trip_with_members(db, trip_id)
    member = require_trip_member(trip, current_user.id, require_active=True)

    exp = await _load_expense(db, trip_id, expense_id)
    if member.role != MemberRole.ORGANIZER and exp.paid_by_user_id != current_user.id:
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Редактировать расход может только его плательщик или организатор",
        )

    new_amount = body.amount if body.amount is not None else exp.amount
    new_paid_by = body.paid_by_user_id if body.paid_by_user_id is not None else exp.paid_by_user_id
    shares_to_check = (
        body.shares
        if body.shares is not None
        else [ExpenseShareInput(user_id=s.user_id, amount=s.amount) for s in exp.shares]
    )
    _validate_shares(trip, new_paid_by, new_amount, shares_to_check)

    if body.plan_event_id is not None:
        pe_res = await db.execute(
            select(PlanEvent).where(PlanEvent.id == body.plan_event_id, PlanEvent.trip_id == trip_id)
        )
        if not pe_res.scalar_one_or_none():
            raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail="Событие плана не найдено в этой поездке")
        exp.plan_event_id = body.plan_event_id

    if body.title is not None:
        exp.title = body.title
    if body.amount is not None:
        exp.amount = body.amount
    if body.category is not None:
        exp.category = body.category
    if body.paid_by_user_id is not None:
        exp.paid_by_user_id = body.paid_by_user_id
    if body.split_type is not None:
        exp.split_type = body.split_type
    if body.receipt_url is not None:
        exp.receipt_url = body.receipt_url
        exp.receipt_uploaded_at = datetime.now(timezone.utc)
    if body.expense_date is not None:
        exp.expense_date = body.expense_date

    if body.shares is not None:
        for old_share in list(exp.shares):
            await db.delete(old_share)
        await db.flush()
        for share in body.shares:
            db.add(ExpenseShare(expense_id=exp.id, user_id=share.user_id, amount=share.amount))

    await db.commit()
    updated = await _load_expense(db, trip_id, exp.id)
    return _to_expense_detail_dto(updated)


@router.delete("/{expense_id}", status_code=status.HTTP_204_NO_CONTENT)
async def delete_expense(
    trip_id: UUID,
    expense_id: UUID,
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    trip = await load_trip_with_members(db, trip_id)
    member = require_trip_member(trip, current_user.id, require_active=True)

    exp = await _load_expense(db, trip_id, expense_id)
    if member.role != MemberRole.ORGANIZER and exp.paid_by_user_id != current_user.id:
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Редактировать расход может только его плательщик или организатор",
        )
    await db.delete(exp)
    await db.commit()
    return Response(status_code=status.HTTP_204_NO_CONTENT)


# ==================== DISPUTES ====================


@router.post("/{expense_id}/disputes", response_model=DisputeDto, status_code=status.HTTP_201_CREATED)
async def create_dispute(
    trip_id: UUID,
    expense_id: UUID,
    body: DisputeCreateRequest,
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    trip = await load_trip_with_members(db, trip_id)
    require_trip_member(trip, current_user.id, require_active=True)

    exp = await _load_expense(db, trip_id, expense_id)

    if body.client_temp_id is not None:
        existing_res = await db.execute(
            select(Dispute)
            .options(selectinload(Dispute.author))
            .where(Dispute.client_temp_id == body.client_temp_id)
        )
        existing = existing_res.scalar_one_or_none()
        if existing:
            return DisputeDto.model_validate(existing)

    dispute = Dispute(
        expense_id=exp.id,
        author_user_id=current_user.id,
        comment=body.comment,
        evidence_url=body.evidence_url,
        status=DisputeStatus.OPEN,
        client_temp_id=body.client_temp_id,
    )
    db.add(dispute)
    exp.is_disputed = True
    await db.commit()

    loaded_res = await db.execute(
        select(Dispute).options(selectinload(Dispute.author)).where(Dispute.id == dispute.id)
    )
    created_dispute = loaded_res.scalar_one()

    await notify_trip_members(
        db,
        trip=trip,
        actor_user_id=current_user.id,
        n_type=NotificationType.EXPENSE_DISPUTED,
        target_type=NotificationTargetType.EXPENSE,
        target_id=exp.id,
        text=f"{current_user.name} отметил расход «{exp.title}» как спорный",
    )

    return DisputeDto.model_validate(created_dispute)


@router.patch("/{expense_id}/disputes/{dispute_id}", response_model=DisputeDto)
async def update_dispute_status(
    trip_id: UUID,
    expense_id: UUID,
    dispute_id: UUID,
    body: DisputeUpdateRequest,
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    trip = await load_trip_with_members(db, trip_id)
    require_trip_member(trip, current_user.id, organizer_only=True, require_active=True)

    exp = await _load_expense(db, trip_id, expense_id)
    dispute = next((d for d in exp.disputes if d.id == dispute_id), None)
    if not dispute:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Спор не найден")

    dispute.status = body.status
    dispute.resolved_at = datetime.now(timezone.utc)
    exp.is_disputed = any(
        d.id != dispute.id and d.status == DisputeStatus.OPEN for d in exp.disputes
    )

    await db.commit()
    await db.refresh(dispute)

    await notify_trip_members(
        db,
        trip=trip,
        actor_user_id=current_user.id,
        n_type=NotificationType.DISPUTE_RESOLVED,
        target_type=NotificationTargetType.EXPENSE,
        target_id=exp.id,
        text=f"{current_user.name} закрыл спор по расходу «{exp.title}»",
    )

    return DisputeDto.model_validate(dispute)
