from datetime import date, datetime
from typing import Literal
from uuid import UUID

from pydantic import BaseModel, ConfigDict, Field, field_validator

from app.utils.validators import normalize_phone, validate_name

from domain.enums import (
    BankHint,
    DisputeStatus,
    ExpenseCategory,
    MemberRole,
    MemberStatus,
    NotificationTargetType,
    NotificationType,
    SplitType,
    TransferStatus,
    TripStatus,
)


class OrmBaseModel(BaseModel):
    """Base DTO configured for ORM attribute mapping."""

    model_config = ConfigDict(from_attributes=True)


# ==================== AUTH & USERS ====================


class LoginRequest(BaseModel):
    phone: str = Field(..., min_length=5, max_length=25)
    name: str | None = Field(default=None, min_length=1, max_length=100)

    @field_validator("phone")
    @classmethod
    def _validate_phone(cls, value: str) -> str:
        return normalize_phone(value)

    @field_validator("name")
    @classmethod
    def _validate_name(cls, value: str | None) -> str | None:
        return validate_name(value) if value is not None else None


class UserDto(OrmBaseModel):
    id: UUID
    phone: str
    name: str
    avatar_url: str | None = None
    created_at: datetime


class AuthResponse(BaseModel):
    access_token: str
    token_type: str = "bearer"
    is_new_user: bool
    user: UserDto


class UserUpdateRequest(BaseModel):
    name: str | None = Field(default=None, min_length=1, max_length=100)
    avatar_url: str | None = None

    @field_validator("name")
    @classmethod
    def _validate_name(cls, value: str | None) -> str | None:
        return validate_name(value) if value is not None else None


# ==================== FILES ====================


class FileUploadResponse(BaseModel):
    url: str
    uploaded_at: datetime


# ==================== TRIPS & MEMBERS ====================


def _parse_flexible_date(value):
    if isinstance(value, datetime):
        return value.date()
    if isinstance(value, str):
        cleaned = value.strip()
        if "T" in cleaned:
            cleaned = cleaned.split("T", 1)[0]
        if "-" in cleaned:
            parts = cleaned.split("-")
            if len(parts) == 3 and all(p.isdigit() for p in parts):
                return date(int(parts[0]), int(parts[1]), int(parts[2]))
        if "." in cleaned:
            parts = cleaned.split(".")
            if len(parts) == 3 and all(p.isdigit() for p in parts):
                return date(int(parts[2]), int(parts[1]), int(parts[0]))
    return value


class TripCreateRequest(BaseModel):
    title: str = Field(..., min_length=1, max_length=120)
    description: str | None = None
    start_date: date | None = None
    end_date: date | None = None

    @field_validator("start_date", "end_date", mode="before")
    @classmethod
    def _validate_dates(cls, value):
        return _parse_flexible_date(value)


class TripUpdateRequest(BaseModel):
    title: str | None = Field(default=None, min_length=1, max_length=120)
    description: str | None = None
    start_date: date | None = None
    end_date: date | None = None

    @field_validator("start_date", "end_date", mode="before")
    @classmethod
    def _validate_dates(cls, value):
        return _parse_flexible_date(value)


class TripMemberDto(OrmBaseModel):
    id: UUID
    user: UserDto
    role: MemberRole
    status: MemberStatus
    joined_at: datetime


class TripSummaryDto(OrmBaseModel):
    id: UUID
    title: str
    description: str | None = None
    start_date: date | None = None
    end_date: date | None = None
    invite_code: str
    status: TripStatus
    members_count: int
    total_spent: int
    my_balance: int
    created_at: datetime


class TripListResponse(BaseModel):
    items: list[TripSummaryDto]


class TripDetailDto(OrmBaseModel):
    id: UUID
    title: str
    description: str | None = None
    start_date: date | None = None
    end_date: date | None = None
    invite_code: str
    invite_link: str
    status: TripStatus
    created_by: UUID
    total_spent: int
    my_balance: int
    can_complete: bool
    members: list[TripMemberDto]
    created_at: datetime


# ==================== PLAN EVENTS ====================


class PlanEventCreateRequest(BaseModel):
    title: str = Field(..., min_length=1, max_length=150)
    scheduled_at: datetime | None = None
    status_note: str | None = Field(default=None, max_length=120)
    planned_cost: int | None = Field(default=None, ge=0)
    client_temp_id: UUID | None = None


class PlanEventUpdateRequest(BaseModel):
    title: str | None = Field(default=None, min_length=1, max_length=150)
    scheduled_at: datetime | None = None
    status_note: str | None = Field(default=None, max_length=120)
    planned_cost: int | None = Field(default=None, ge=0)


class PlanEventDto(OrmBaseModel):
    id: UUID
    trip_id: UUID
    title: str
    scheduled_at: datetime | None = None
    status_note: str | None = None
    planned_cost: int | None = None
    created_by: UUID
    client_temp_id: UUID | None = None
    created_at: datetime


class PlanEventListResponse(BaseModel):
    items: list[PlanEventDto]


# ==================== EXPENSES & DISPUTES ====================


class ExpenseShareInput(BaseModel):
    user_id: UUID
    amount: int = Field(..., ge=0)


class ExpenseShareDto(OrmBaseModel):
    id: UUID
    user_id: UUID
    user_name: str
    amount: int


class ExpenseCreateRequest(BaseModel):
    plan_event_id: UUID | None = None
    title: str = Field(..., min_length=1, max_length=150)
    amount: int = Field(..., gt=0)
    category: ExpenseCategory = ExpenseCategory.OTHER
    paid_by_user_id: UUID
    split_type: SplitType
    receipt_url: str | None = None
    expense_date: datetime
    client_temp_id: UUID | None = None
    shares: list[ExpenseShareInput] = Field(..., min_length=1)


class ExpenseUpdateRequest(BaseModel):
    plan_event_id: UUID | None = None
    title: str | None = Field(default=None, min_length=1, max_length=150)
    amount: int | None = Field(default=None, gt=0)
    category: ExpenseCategory | None = None
    paid_by_user_id: UUID | None = None
    split_type: SplitType | None = None
    receipt_url: str | None = None
    expense_date: datetime | None = None
    shares: list[ExpenseShareInput] | None = Field(default=None, min_length=1)


class DisputeCreateRequest(BaseModel):
    comment: str = Field(..., min_length=1)
    evidence_url: str | None = None
    client_temp_id: UUID | None = None


class DisputeUpdateRequest(BaseModel):
    status: Literal[DisputeStatus.RESOLVED, DisputeStatus.CANCELLED]


class DisputeDto(OrmBaseModel):
    id: UUID
    expense_id: UUID
    author: UserDto
    comment: str
    evidence_url: str | None = None
    status: DisputeStatus
    client_temp_id: UUID | None = None
    created_at: datetime
    resolved_at: datetime | None = None


class ExpenseDto(OrmBaseModel):
    id: UUID
    trip_id: UUID
    plan_event_id: UUID | None = None
    title: str
    amount: int
    category: ExpenseCategory
    paid_by: UserDto
    created_by_user_id: UUID
    split_type: SplitType
    is_disputed: bool
    receipt_url: str | None = None
    receipt_uploaded_at: datetime | None = None
    expense_date: datetime
    client_temp_id: UUID | None = None
    shares: list[ExpenseShareDto]
    created_at: datetime


class ExpenseDetailDto(ExpenseDto):
    disputes: list[DisputeDto] = Field(default_factory=list)


class ExpenseListResponse(BaseModel):
    items: list[ExpenseDto]


# ==================== BALANCES & TRANSFERS ====================


class MemberBalanceDto(BaseModel):
    user: UserDto
    paid_amount: int
    share_amount: int
    sent_confirmed: int
    received_confirmed: int
    net_balance: int


class SuggestedTransferDto(BaseModel):
    from_user: UserDto
    to_user: UserDto
    amount: int


class TripBalancesResponse(BaseModel):
    trip_id: UUID
    total_spent: int
    is_settled: bool
    has_open_disputes: bool
    has_pending_transfers: bool
    member_balances: list[MemberBalanceDto]
    suggested_transfers: list[SuggestedTransferDto]


class TransferCreateRequest(BaseModel):
    to_user_id: UUID
    amount: int = Field(..., gt=0)
    bank_hint: BankHint | None = None
    comment: str | None = Field(default=None, max_length=255)
    sticker: str | None = Field(default=None, max_length=16)
    client_temp_id: UUID | None = None


class TransferRemindRequest(BaseModel):
    debtor_user_id: UUID
    amount: int = Field(..., gt=0)


class SettlementTransferDto(OrmBaseModel):
    id: UUID
    trip_id: UUID
    from_user: UserDto
    to_user: UserDto
    amount: int
    bank_hint: BankHint | None = None
    comment: str | None = None
    sticker: str | None = None
    status: TransferStatus
    client_temp_id: UUID | None = None
    created_at: datetime
    confirmed_at: datetime | None = None


class TransferListResponse(BaseModel):
    items: list[SettlementTransferDto]


# ==================== NOTIFICATIONS & WEBSOCKET ====================


class NotificationDto(OrmBaseModel):
    id: UUID
    user_id: UUID
    trip_id: UUID
    actor: UserDto | None = None
    type: NotificationType
    target_type: NotificationTargetType
    target_id: UUID
    text: str
    is_read: bool
    created_at: datetime


class NotificationListResponse(BaseModel):
    unread_count: int
    items: list[NotificationDto]


class WsNotificationEvent(BaseModel):
    event: Literal["notification.created"] = "notification.created"
    unread_count: int
    payload: NotificationDto
