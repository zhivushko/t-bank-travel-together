from enum import Enum


class TripStatus(str, Enum):
    ACTIVE = "ACTIVE"
    COMPLETED = "COMPLETED"
    ARCHIVED = "ARCHIVED"


class MemberRole(str, Enum):
    ORGANIZER = "ORGANIZER"
    MEMBER = "MEMBER"


class MemberStatus(str, Enum):
    ACTIVE = "ACTIVE"
    PENDING = "PENDING"


class ExpenseCategory(str, Enum):
    FOOD = "FOOD"
    TRANSPORT = "TRANSPORT"
    HOUSING = "HOUSING"
    SERVICES = "SERVICES"
    OTHER = "OTHER"


class SplitType(str, Enum):
    EQUAL = "EQUAL"
    EXACT = "EXACT"


class DisputeStatus(str, Enum):
    OPEN = "OPEN"
    RESOLVED = "RESOLVED"
    CANCELLED = "CANCELLED"


class BankHint(str, Enum):
    TBANK = "TBANK"
    SBER = "SBER"
    GPB = "GPB"


class TransferStatus(str, Enum):
    MARKED_PAID = "MARKED_PAID"
    CONFIRMED = "CONFIRMED"
    REJECTED = "REJECTED"


class NotificationType(str, Enum):
    EXPENSE_ADDED = "EXPENSE_ADDED"
    EXPENSE_DISPUTED = "EXPENSE_DISPUTED"
    DISPUTE_RESOLVED = "DISPUTE_RESOLVED"
    TRANSFER_MARKED = "TRANSFER_MARKED"
    TRANSFER_CONFIRMED = "TRANSFER_CONFIRMED"
    TRANSFER_REJECTED = "TRANSFER_REJECTED"
    TRANSFER_REMINDER = "TRANSFER_REMINDER"
    TRIP_INVITE = "TRIP_INVITE"


class NotificationTargetType(str, Enum):
    EXPENSE = "EXPENSE"
    DISPUTE = "DISPUTE"
    TRANSFER = "TRANSFER"
    TRIP = "TRIP"
