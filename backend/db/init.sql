CREATE EXTENSION IF NOT EXISTS "pgcrypto";

-- ==================== ENUMS ====================

CREATE TYPE trip_status AS ENUM ('ACTIVE', 'COMPLETED', 'ARCHIVED');
CREATE TYPE member_role AS ENUM ('ORGANIZER', 'MEMBER');
CREATE TYPE member_status AS ENUM ('ACTIVE', 'PENDING');
CREATE TYPE expense_category AS ENUM ('FOOD', 'TRANSPORT', 'HOUSING', 'SERVICES', 'OTHER');
CREATE TYPE split_type AS ENUM ('EQUAL', 'EXACT');
CREATE TYPE dispute_status AS ENUM ('OPEN', 'RESOLVED', 'CANCELLED');
CREATE TYPE bank_hint AS ENUM ('TBANK', 'SBER', 'GPB');
CREATE TYPE transfer_status AS ENUM ('MARKED_PAID', 'CONFIRMED', 'REJECTED');
CREATE TYPE notification_type AS ENUM (
    'EXPENSE_ADDED',
    'EXPENSE_DISPUTED',
    'DISPUTE_RESOLVED',
    'TRANSFER_MARKED',
    'TRANSFER_CONFIRMED',
    'TRANSFER_REJECTED',
    'TRANSFER_REMINDER',
    'TRIP_INVITE'
);
CREATE TYPE notification_target_type AS ENUM ('EXPENSE', 'DISPUTE', 'TRANSFER', 'TRIP');

-- ==================== TABLES ====================

CREATE TABLE users (
    id          UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    phone       VARCHAR(20) NOT NULL UNIQUE,
    name        VARCHAR(100) NOT NULL,
    avatar_url  TEXT,
    created_at  TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE trips (
    id          UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    title       VARCHAR(120) NOT NULL,
    description TEXT,
    start_date  DATE,
    end_date    DATE,
    invite_code VARCHAR(32) NOT NULL UNIQUE,
    status      trip_status NOT NULL DEFAULT 'ACTIVE',
    created_by  UUID NOT NULL REFERENCES users(id),
    created_at  TIMESTAMPTZ NOT NULL DEFAULT now(),
    CONSTRAINT chk_trip_dates CHECK (end_date IS NULL OR start_date IS NULL OR end_date >= start_date)
);

CREATE TABLE trip_members (
    id         UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    trip_id    UUID NOT NULL REFERENCES trips(id) ON DELETE CASCADE,
    user_id    UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    role       member_role NOT NULL DEFAULT 'MEMBER',
    status     member_status NOT NULL DEFAULT 'ACTIVE',
    joined_at  TIMESTAMPTZ NOT NULL DEFAULT now(),
    CONSTRAINT uq_trip_member UNIQUE (trip_id, user_id)
);

CREATE TABLE plan_events (
    id             UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    trip_id        UUID NOT NULL REFERENCES trips(id) ON DELETE CASCADE,
    title          VARCHAR(150) NOT NULL,
    scheduled_at   TIMESTAMPTZ,
    status_note    VARCHAR(120),
    planned_cost   BIGINT CHECK (planned_cost IS NULL OR planned_cost >= 0),
    created_by     UUID NOT NULL REFERENCES users(id),
    client_temp_id UUID UNIQUE,
    created_at     TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE expenses (
    id                  UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    trip_id             UUID NOT NULL REFERENCES trips(id) ON DELETE CASCADE,
    plan_event_id       UUID REFERENCES plan_events(id) ON DELETE SET NULL,
    title               VARCHAR(150) NOT NULL,
    amount              BIGINT NOT NULL CHECK (amount > 0),
    category            expense_category NOT NULL DEFAULT 'OTHER',
    paid_by_user_id     UUID NOT NULL REFERENCES users(id),
    created_by_user_id  UUID NOT NULL REFERENCES users(id),
    split_type          split_type NOT NULL,
    is_disputed         BOOLEAN NOT NULL DEFAULT FALSE,
    receipt_url         TEXT,
    receipt_uploaded_at TIMESTAMPTZ,
    expense_date        TIMESTAMPTZ NOT NULL,
    client_temp_id      UUID UNIQUE,
    created_at          TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE expense_shares (
    id         UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    expense_id UUID NOT NULL REFERENCES expenses(id) ON DELETE CASCADE,
    user_id    UUID NOT NULL REFERENCES users(id),
    amount     BIGINT NOT NULL CHECK (amount >= 0),
    CONSTRAINT uq_expense_share UNIQUE (expense_id, user_id)
);

CREATE TABLE disputes (
    id             UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    expense_id     UUID NOT NULL REFERENCES expenses(id) ON DELETE CASCADE,
    author_user_id UUID NOT NULL REFERENCES users(id),
    comment        TEXT NOT NULL,
    evidence_url   TEXT,
    status         dispute_status NOT NULL DEFAULT 'OPEN',
    client_temp_id UUID UNIQUE,
    created_at     TIMESTAMPTZ NOT NULL DEFAULT now(),
    resolved_at    TIMESTAMPTZ
);

CREATE TABLE settlement_transfers (
    id             UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    trip_id        UUID NOT NULL REFERENCES trips(id) ON DELETE CASCADE,
    from_user_id   UUID NOT NULL REFERENCES users(id),
    to_user_id     UUID NOT NULL REFERENCES users(id),
    amount         BIGINT NOT NULL CHECK (amount > 0),
    bank_hint      bank_hint,
    comment        VARCHAR(255),
    sticker        VARCHAR(16),
    status         transfer_status NOT NULL DEFAULT 'MARKED_PAID',
    client_temp_id UUID UNIQUE,
    created_at     TIMESTAMPTZ NOT NULL DEFAULT now(),
    confirmed_at   TIMESTAMPTZ,
    CONSTRAINT chk_transfer_users CHECK (from_user_id <> to_user_id)
);

CREATE TABLE notifications (
    id            UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id       UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    trip_id       UUID NOT NULL REFERENCES trips(id) ON DELETE CASCADE,
    actor_user_id UUID REFERENCES users(id) ON DELETE SET NULL,
    type          notification_type NOT NULL,
    target_type   notification_target_type NOT NULL,
    target_id     UUID NOT NULL,
    text          TEXT NOT NULL,
    is_read       BOOLEAN NOT NULL DEFAULT FALSE,
    created_at    TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- ==================== INDEXES ====================

CREATE INDEX idx_trip_members_user ON trip_members(user_id);
CREATE INDEX idx_plan_events_trip ON plan_events(trip_id, scheduled_at);
CREATE INDEX idx_expenses_trip_date ON expenses(trip_id, expense_date DESC);
CREATE INDEX idx_expense_shares_user ON expense_shares(user_id);
CREATE INDEX idx_disputes_expense_status ON disputes(expense_id, status);
CREATE INDEX idx_transfers_trip_status ON settlement_transfers(trip_id, status);
CREATE INDEX idx_notifications_user_unread ON notifications(user_id, is_read, created_at DESC);

-- ==================== TRIGGER: SYNC expenses.is_disputed ====================

CREATE OR REPLACE FUNCTION sync_expense_is_disputed()
RETURNS TRIGGER AS $$
DECLARE
    target_expense_id UUID;
BEGIN
    target_expense_id := COALESCE(NEW.expense_id, OLD.expense_id);

    UPDATE expenses
    SET is_disputed = EXISTS (
        SELECT 1
        FROM disputes
        WHERE expense_id = target_expense_id
          AND status = 'OPEN'
    )
    WHERE id = target_expense_id;

    RETURN NULL;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER trg_sync_expense_is_disputed
AFTER INSERT OR UPDATE OF status OR DELETE ON disputes
FOR EACH ROW
EXECUTE FUNCTION sync_expense_is_disputed();