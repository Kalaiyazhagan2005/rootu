-- Migration 004: Safety Contacts, Safe Ride Dead-Man's Switch Escalation, Photo Pins, Geofence Extensions, and Push Notifications

-- 1. User Saved Emergency Contacts
CREATE TABLE IF NOT EXISTS safety_contacts (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    name VARCHAR(100) NOT NULL,
    phone_e164 VARCHAR(20) NOT NULL,
    relationship VARCHAR(60) NOT NULL DEFAULT 'Emergency Contact',
    is_primary BOOLEAN NOT NULL DEFAULT FALSE,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    UNIQUE (user_id, phone_e164)
);

CREATE INDEX IF NOT EXISTS idx_safety_contacts_user ON safety_contacts(user_id);

-- 2. Extend safe_ride_sessions with 1-hour check-in interval, 2-reminder escalation, and latest GPS snapshot
ALTER TABLE safe_ride_sessions
    ADD COLUMN IF NOT EXISTS checkin_interval_minutes INTEGER NOT NULL DEFAULT 60 CHECK (checkin_interval_minutes >= 1 AND checkin_interval_minutes <= 480),
    ADD COLUMN IF NOT EXISTS reminder_count INTEGER NOT NULL DEFAULT 0 CHECK (reminder_count >= 0 AND reminder_count <= 5),
    ADD COLUMN IF NOT EXISTS last_reminder_at TIMESTAMPTZ,
    ADD COLUMN IF NOT EXISTS last_lat DOUBLE PRECISION,
    ADD COLUMN IF NOT EXISTS last_lng DOUBLE PRECISION,
    ADD COLUMN IF NOT EXISTS last_location_label VARCHAR(180),
    ADD COLUMN IF NOT EXISTS note VARCHAR(300),
    ADD COLUMN IF NOT EXISTS escalated_at TIMESTAMPTZ,
    ADD COLUMN IF NOT EXISTS completed_at TIMESTAMPTZ;

CREATE INDEX IF NOT EXISTS idx_safe_ride_user_status ON safe_ride_sessions(user_id, status);
CREATE INDEX IF NOT EXISTS idx_safe_ride_due ON safe_ride_sessions(status, next_checkin_due_at);

-- 3. Immutable audit trail of Safe Ride gentle reminders & emergency SMS alerts
CREATE TABLE IF NOT EXISTS safe_ride_dispatches (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    session_id UUID NOT NULL REFERENCES safe_ride_sessions(id) ON DELETE CASCADE,
    user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    dispatch_type VARCHAR(24) NOT NULL CHECK (dispatch_type IN ('REMINDER_1', 'REMINDER_2', 'EMERGENCY_SMS', 'SOS')),
    recipient_phone_e164 VARCHAR(20),
    message_body TEXT NOT NULL,
    delivery_status VARCHAR(24) NOT NULL DEFAULT 'SENT',
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_safe_ride_dispatches_session ON safe_ride_dispatches(session_id, created_at DESC);

-- 4. Extend geofence_alarms for arrival/departure types and trigger state
ALTER TABLE geofence_alarms
    ADD COLUMN IF NOT EXISTS alarm_type VARCHAR(24) NOT NULL DEFAULT 'ARRIVAL',
    ADD COLUMN IF NOT EXISTS triggered_at TIMESTAMPTZ;

-- 5. Community Photo & Location Pins
CREATE TABLE IF NOT EXISTS photo_pins (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    title VARCHAR(100) NOT NULL,
    caption VARCHAR(400),
    category VARCHAR(24) NOT NULL DEFAULT 'SCENIC' CHECK (category IN ('SCENIC', 'TEA_BREAK', 'FUEL', 'HAZARD', 'MEETUP')),
    latitude DOUBLE PRECISION NOT NULL CHECK (latitude >= -90 AND latitude <= 90),
    longitude DOUBLE PRECISION NOT NULL CHECK (longitude >= -180 AND longitude <= 180),
    image_url TEXT,
    visibility VARCHAR(16) NOT NULL DEFAULT 'PUBLIC' CHECK (visibility IN ('PUBLIC', 'FRIENDS', 'TRIP')),
    trip_id UUID REFERENCES trips(id) ON DELETE SET NULL,
    status VARCHAR(16) NOT NULL DEFAULT 'ACTIVE' CHECK (status IN ('ACTIVE', 'HIDDEN')),
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_photo_pins_coords ON photo_pins(latitude, longitude) WHERE status = 'ACTIVE';
CREATE INDEX IF NOT EXISTS idx_photo_pins_user ON photo_pins(user_id);

CREATE TABLE IF NOT EXISTS photo_pin_reports (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    pin_id UUID NOT NULL REFERENCES photo_pins(id) ON DELETE CASCADE,
    reporter_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    reason VARCHAR(400) NOT NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    UNIQUE (pin_id, reporter_id)
);

-- 6. Device Push Tokens & User Notifications Feed
CREATE TABLE IF NOT EXISTS device_push_tokens (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    platform VARCHAR(16) NOT NULL CHECK (platform IN ('ANDROID', 'IOS', 'WEB')),
    push_token VARCHAR(512) NOT NULL,
    is_active BOOLEAN NOT NULL DEFAULT TRUE,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    UNIQUE (user_id, push_token)
);

CREATE INDEX IF NOT EXISTS idx_device_push_tokens_user ON device_push_tokens(user_id) WHERE is_active = TRUE;

CREATE TABLE IF NOT EXISTS user_notifications (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    category VARCHAR(32) NOT NULL,
    title VARCHAR(140) NOT NULL,
    body TEXT NOT NULL,
    data JSONB NOT NULL DEFAULT '{}'::jsonb,
    delivery_status VARCHAR(24) NOT NULL DEFAULT 'QUEUED',
    read_at TIMESTAMPTZ,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_user_notifications_user_time ON user_notifications(user_id, created_at DESC);

