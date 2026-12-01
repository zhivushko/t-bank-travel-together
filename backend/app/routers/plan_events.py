from uuid import UUID

from fastapi import APIRouter, Depends, HTTPException, Response, status
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from app.database import get_db
from app.dto import (
    PlanEventCreateRequest,
    PlanEventDto,
    PlanEventListResponse,
    PlanEventUpdateRequest,
)
from app.models import PlanEvent, Trip, User
from app.security import get_current_user
from app.services.trip_access import load_trip_with_members, require_trip_member

router = APIRouter(prefix="/trips/{trip_id}/plan-events", tags=["Plan Events"])


def _validate_event_dates(trip: Trip, scheduled_at) -> None:
    if scheduled_at is None:
        return
    event_date = scheduled_at.date()
    if trip.start_date is not None and event_date < trip.start_date:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail=f"Дата события ({event_date}) не может быть раньше начала поездки ({trip.start_date})",
        )
    if trip.end_date is not None and event_date > trip.end_date:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail=f"Дата события ({event_date}) не может быть позже окончания поездки ({trip.end_date})",
        )


@router.get("/", response_model=PlanEventListResponse)
async def list_plan_events(
    trip_id: UUID,
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    trip = await load_trip_with_members(db, trip_id)
    require_trip_member(trip, current_user.id)

    result = await db.execute(
        select(PlanEvent)
        .where(PlanEvent.trip_id == trip_id)
        .order_by(PlanEvent.scheduled_at.asc().nulls_last(), PlanEvent.created_at.asc())
    )
    return PlanEventListResponse(items=result.scalars().all())


@router.post("/", response_model=PlanEventDto, status_code=status.HTTP_201_CREATED)
async def create_plan_event(
    trip_id: UUID,
    body: PlanEventCreateRequest,
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    trip = await load_trip_with_members(db, trip_id)
    require_trip_member(trip, current_user.id, require_active=True)

    if body.client_temp_id is not None:
        existing = await db.execute(
            select(PlanEvent).where(PlanEvent.client_temp_id == body.client_temp_id)
        )
        found = existing.scalar_one_or_none()
        if found:
            return found

    _validate_event_dates(trip, body.scheduled_at)

    event = PlanEvent(
        trip_id=trip_id,
        title=body.title,
        scheduled_at=body.scheduled_at,
        status_note=body.status_note,
        planned_cost=body.planned_cost,
        created_by=current_user.id,
        client_temp_id=body.client_temp_id,
    )
    db.add(event)
    await db.commit()
    await db.refresh(event)
    return event


@router.patch("/{event_id}", response_model=PlanEventDto)
async def update_plan_event(
    trip_id: UUID,
    event_id: UUID,
    body: PlanEventUpdateRequest,
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    trip = await load_trip_with_members(db, trip_id)
    require_trip_member(trip, current_user.id, require_active=True)

    result = await db.execute(
        select(PlanEvent).where(PlanEvent.id == event_id, PlanEvent.trip_id == trip_id)
    )
    event = result.scalar_one_or_none()
    if not event:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Событие плана не найдено")

    if body.title is not None:
        event.title = body.title
    if body.scheduled_at is not None:
        _validate_event_dates(trip, body.scheduled_at)
        event.scheduled_at = body.scheduled_at
    if body.status_note is not None:
        event.status_note = body.status_note
    if body.planned_cost is not None:
        event.planned_cost = body.planned_cost

    await db.commit()
    await db.refresh(event)
    return event


@router.delete("/{event_id}", status_code=status.HTTP_204_NO_CONTENT)
async def delete_plan_event(
    trip_id: UUID,
    event_id: UUID,
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    trip = await load_trip_with_members(db, trip_id)
    require_trip_member(trip, current_user.id, require_active=True)

    result = await db.execute(
        select(PlanEvent).where(PlanEvent.id == event_id, PlanEvent.trip_id == trip_id)
    )
    event = result.scalar_one_or_none()
    if not event:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Событие плана не найдено")

    await db.delete(event)
    await db.commit()
    return Response(status_code=status.HTTP_204_NO_CONTENT)
