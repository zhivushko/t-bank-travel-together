import secrets
from uuid import UUID

from fastapi import APIRouter, Depends, HTTPException, Response, status
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession
from sqlalchemy.orm import selectinload

from app.database import get_db
from app.dto import (
    TripCreateRequest,
    TripDetailDto,
    TripListResponse,
    TripSummaryDto,
    TripUpdateRequest,
)
from app.models import Expense, ExpenseShare, SettlementTransfer, Trip, TripMember, User
from app.security import get_current_user
from app.services.balances import calculate_trip_balances
from app.services.trip_access import load_trip_with_members, require_trip_member
from domain.enums import MemberRole, MemberStatus, TripStatus

router = APIRouter(prefix="/trips", tags=["Trips"])


async def _to_trip_detail(db: AsyncSession, trip: Trip, current_user_id: UUID) -> TripDetailDto:
    balances = await calculate_trip_balances(db, trip)
    my_balance = next(
        (mb.net_balance for mb in balances.member_balances if mb.user.id == current_user_id),
        0,
    )
    return TripDetailDto(
        id=trip.id,
        title=trip.title,
        description=trip.description,
        start_date=trip.start_date,
        end_date=trip.end_date,
        invite_code=trip.invite_code,
        invite_link=f"t-travel.app/join/{trip.invite_code}",
        status=trip.status,
        created_by=trip.created_by,
        total_spent=balances.total_spent,
        my_balance=my_balance,
        can_complete=balances.is_settled and trip.status == TripStatus.ACTIVE,
        members=trip.members,
        created_at=trip.created_at,
    )


@router.get("/", response_model=TripListResponse)
async def list_trips(
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    result = await db.execute(
        select(Trip)
        .join(TripMember, TripMember.trip_id == Trip.id)
        .options(selectinload(Trip.members).selectinload(TripMember.user))
        .where(TripMember.user_id == current_user.id)
        .order_by(Trip.created_at.desc())
    )
    trips = result.scalars().unique().all()

    items: list[TripSummaryDto] = []
    for trip in trips:
        balances = await calculate_trip_balances(db, trip)
        my_balance = next(
            (mb.net_balance for mb in balances.member_balances if mb.user.id == current_user.id),
            0,
        )
        items.append(
            TripSummaryDto(
                id=trip.id,
                title=trip.title,
                description=trip.description,
                start_date=trip.start_date,
                end_date=trip.end_date,
                invite_code=trip.invite_code,
                status=trip.status,
                members_count=len(trip.members),
                total_spent=balances.total_spent,
                my_balance=my_balance,
                created_at=trip.created_at,
            )
        )
    return TripListResponse(items=items)


@router.post("/", response_model=TripDetailDto, status_code=status.HTTP_201_CREATED)
async def create_trip(
    trip_inp: TripCreateRequest,
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    if trip_inp.start_date and trip_inp.end_date and trip_inp.end_date < trip_inp.start_date:
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail="Дата окончания раньше даты начала")

    code = secrets.token_hex(4).upper()
    trip = Trip(
        title=trip_inp.title,
        description=trip_inp.description,
        start_date=trip_inp.start_date,
        end_date=trip_inp.end_date,
        invite_code=code,
        created_by=current_user.id,
    )
    db.add(trip)
    await db.flush()

    member = TripMember(
        trip_id=trip.id,
        user_id=current_user.id,
        role=MemberRole.ORGANIZER,
        status=MemberStatus.ACTIVE,
    )
    db.add(member)
    await db.commit()

    created_trip = await load_trip_with_members(db, trip.id)
    return await _to_trip_detail(db, created_trip, current_user.id)


@router.post("/join/{invite_code}", response_model=TripDetailDto)
async def join_trip(
    invite_code: str,
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    result = await db.execute(
        select(Trip)
        .options(selectinload(Trip.members).selectinload(TripMember.user))
        .where(Trip.invite_code == invite_code.strip().upper())
    )
    trip = result.scalar_one_or_none()
    if not trip:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Неверный код приглашения")

    already_member = any(m.user_id == current_user.id for m in trip.members)
    if not already_member:
        if trip.status != TripStatus.ACTIVE:
            raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail="Нельзя вступить в завершённую поездку")

        db.add(
            TripMember(
                trip_id=trip.id,
                user_id=current_user.id,
                role=MemberRole.MEMBER,
                status=MemberStatus.ACTIVE,
            )
        )
        await db.commit()
        trip = await load_trip_with_members(db, trip.id)

    return await _to_trip_detail(db, trip, current_user.id)


@router.get("/{trip_id}", response_model=TripDetailDto)
async def get_trip(
    trip_id: UUID,
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    trip = await load_trip_with_members(db, trip_id)
    require_trip_member(trip, current_user.id)
    return await _to_trip_detail(db, trip, current_user.id)


@router.patch("/{trip_id}", response_model=TripDetailDto)
async def update_trip(
    trip_id: UUID,
    update: TripUpdateRequest,
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    trip = await load_trip_with_members(db, trip_id)
    require_trip_member(trip, current_user.id, organizer_only=True, require_active=True)

    if update.title is not None:
        trip.title = update.title
    if update.description is not None:
        trip.description = update.description
    if update.start_date is not None:
        trip.start_date = update.start_date
    if update.end_date is not None:
        trip.end_date = update.end_date

    if trip.start_date and trip.end_date and trip.end_date < trip.start_date:
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail="Дата окончания раньше даты начала")

    await db.commit()
    trip = await load_trip_with_members(db, trip.id)
    return await _to_trip_detail(db, trip, current_user.id)


@router.post("/{trip_id}/complete", response_model=TripDetailDto)
async def complete_trip(
    trip_id: UUID,
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    trip = await load_trip_with_members(db, trip_id)
    require_trip_member(trip, current_user.id, organizer_only=True, require_active=True)

    balances = await calculate_trip_balances(db, trip)
    if not balances.is_settled:
        reasons = []
        if any(mb.net_balance != 0 for mb in balances.member_balances):
            reasons.append("есть непогашенные долги")
        if balances.has_open_disputes:
            reasons.append("есть открытые споры")
        if balances.has_pending_transfers:
            reasons.append("есть неподтверждённые переводы")
        raise HTTPException(
            status_code=status.HTTP_409_CONFLICT,
            detail=f"Нельзя завершить поездку: {', '.join(reasons)}",
        )

    trip.status = TripStatus.COMPLETED
    await db.commit()
    trip = await load_trip_with_members(db, trip.id)
    return await _to_trip_detail(db, trip, current_user.id)


@router.delete("/{trip_id}/members/{user_id}", status_code=status.HTTP_204_NO_CONTENT)
async def remove_member(
    trip_id: UUID,
    user_id: UUID,
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    trip = await load_trip_with_members(db, trip_id)
    require_trip_member(trip, current_user.id, organizer_only=True, require_active=True)

    if user_id == current_user.id:
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail="Организатор не может удалить сам себя")

    target = next((m for m in trip.members if m.user_id == user_id), None)
    if not target:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Участник не найден")

    has_expense = (
        await db.execute(
            select(Expense.id).where(
                Expense.trip_id == trip_id,
                (Expense.paid_by_user_id == user_id) | (Expense.created_by_user_id == user_id),
            ).limit(1)
        )
    ).scalar_one_or_none()
    has_share = (
        await db.execute(
            select(ExpenseShare.id)
            .join(Expense, Expense.id == ExpenseShare.expense_id)
            .where(Expense.trip_id == trip_id, ExpenseShare.user_id == user_id)
            .limit(1)
        )
    ).scalar_one_or_none()
    has_transfer = (
        await db.execute(
            select(SettlementTransfer.id).where(
                SettlementTransfer.trip_id == trip_id,
                (SettlementTransfer.from_user_id == user_id) | (SettlementTransfer.to_user_id == user_id),
            ).limit(1)
        )
    ).scalar_one_or_none()

    if has_expense or has_share or has_transfer:
        raise HTTPException(
            status_code=status.HTTP_409_CONFLICT,
            detail="Нельзя удалить участника, у которого есть расходы, доли или переводы в поездке",
        )

    await db.delete(target)
    await db.commit()
    return Response(status_code=status.HTTP_204_NO_CONTENT)
