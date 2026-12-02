from collections import defaultdict
from uuid import UUID

from fastapi import WebSocket
from sqlalchemy import func, select
from sqlalchemy.ext.asyncio import AsyncSession
from sqlalchemy.orm import selectinload

from app.dto import NotificationDto, WsNotificationEvent
from app.models import Notification, Trip
from domain.enums import NotificationTargetType, NotificationType


class NotificationConnectionManager:
    """In-memory WebSocket connection registry keyed by user_id."""

    def __init__(self) -> None:
        self._connections: dict[UUID, set[WebSocket]] = defaultdict(set)

    async def connect(self, user_id: UUID, websocket: WebSocket) -> None:
        await websocket.accept()
        self._connections[user_id].add(websocket)

    def disconnect(self, user_id: UUID, websocket: WebSocket) -> None:
        conns = self._connections.get(user_id)
        if not conns:
            return
        conns.discard(websocket)
        if not conns:
            self._connections.pop(user_id, None)

    async def send_to_user(self, user_id: UUID, event: WsNotificationEvent) -> None:
        conns = list(self._connections.get(user_id, ()))
        if not conns:
            return
        payload_json = event.model_dump(mode="json")
        for ws in conns:
            try:
                await ws.send_json(payload_json)
            except Exception:
                self.disconnect(user_id, ws)


ws_manager = NotificationConnectionManager()


async def _get_unread_count(db: AsyncSession, user_id: UUID) -> int:
    res = await db.execute(
        select(func.count())
        .select_from(Notification)
        .where(Notification.user_id == user_id, Notification.is_read.is_(False))
    )
    return int(res.scalar_one())


async def create_and_push_notification(
    db: AsyncSession,
    *,
    user_id: UUID,
    trip_id: UUID,
    actor_user_id: UUID | None,
    n_type: NotificationType,
    target_type: NotificationTargetType,
    target_id: UUID,
    text: str,
) -> Notification:
    notification = Notification(
        user_id=user_id,
        trip_id=trip_id,
        actor_user_id=actor_user_id,
        type=n_type,
        target_type=target_type,
        target_id=target_id,
        text=text,
        is_read=False,
    )
    db.add(notification)
    await db.commit()

    loaded = await db.execute(
        select(Notification)
        .options(selectinload(Notification.actor))
        .where(Notification.id == notification.id)
    )
    notif_obj = loaded.scalar_one()
    unread = await _get_unread_count(db, user_id)

    event = WsNotificationEvent(
        unread_count=unread,
        payload=NotificationDto.model_validate(notif_obj),
    )
    await ws_manager.send_to_user(user_id, event)
    return notif_obj


async def notify_trip_members(
    db: AsyncSession,
    *,
    trip: Trip,
    actor_user_id: UUID,
    n_type: NotificationType,
    target_type: NotificationTargetType,
    target_id: UUID,
    text: str,
) -> None:
    for member in trip.members:
        if member.user_id == actor_user_id:
            continue
        await create_and_push_notification(
            db,
            user_id=member.user_id,
            trip_id=trip.id,
            actor_user_id=actor_user_id,
            n_type=n_type,
            target_type=target_type,
            target_id=target_id,
            text=text,
        )
