from uuid import UUID

from fastapi import HTTPException, status
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession
from sqlalchemy.orm import selectinload

from app.models import Trip, TripMember
from domain.enums import MemberRole, TripStatus


async def load_trip_with_members(db: AsyncSession, trip_id: UUID) -> Trip:
    result = await db.execute(
        select(Trip)
        .options(selectinload(Trip.members).selectinload(TripMember.user))
        .where(Trip.id == trip_id)
    )
    trip = result.scalar_one_or_none()
    if not trip:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Поездка не найдена")
    return trip


def require_trip_member(
    trip: Trip,
    user_id: UUID,
    *,
    organizer_only: bool = False,
    require_active: bool = False,
) -> TripMember:
    member = next((m for m in trip.members if m.user_id == user_id), None)
    if not member:
        raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="Вы не участвуете в данной поездке")
    if organizer_only and member.role != MemberRole.ORGANIZER:
        raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="Доступно только организатору поездки")
    if require_active and trip.status != TripStatus.ACTIVE:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="Нельзя изменять данные завершённой или архивной поездки",
        )
    return member
