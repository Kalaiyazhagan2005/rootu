-- Migration 003: Stranger Trips Discovery, Double Opt-In Requests, Safety Reports, and Encrypted Chat Isolation

CREATE TABLE IF NOT EXISTS stranger_trips (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    host_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    title VARCHAR(100) NOT NULL,
    meet_name VARCHAR(150) NOT NULL,
    meet_lat DOUBLE PRECISION NOT NULL CHECK (meet_lat >= -90 AND meet_lat <= 90),
    meet_lng DOUBLE PRECISION NOT NULL CHECK (meet_lng >= -180 AND meet_lng <= 180),
    dest_name VARCHAR(150) NOT NULL,
    dest_lat DOUBLE PRECISION NOT NULL CHECK (dest_lat >= -90 AND dest_lat <= 90),
    dest_lng DOUBLE PRECISION NOT NULL CHECK (dest_lng >= -180 AND dest_lng <= 180),
    departure_at TIMESTAMPTZ NOT NULL,
    max_seats INTEGER NOT NULL DEFAULT 3 CHECK (max_seats >= 1 AND max_seats <= 20),
    vehicle_type VARCHAR(16) NOT NULL DEFAULT 'BIKE' CHECK (vehicle_type IN ('BIKE', 'CAR', 'OTHER')),
    notes VARCHAR(400),
    status VARCHAR(20) NOT NULL DEFAULT 'OPEN' CHECK (status IN ('OPEN', 'FULL', 'STARTED', 'COMPLETED', 'CANCELLED')),
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_stranger_trips_status_departure ON stranger_trips(status, departure_at);
CREATE INDEX IF NOT EXISTS idx_stranger_trips_host_id ON stranger_trips(host_id);
CREATE INDEX IF NOT EXISTS idx_stranger_trips_coords ON stranger_trips(meet_lat, meet_lng);

CREATE TABLE IF NOT EXISTS stranger_trip_requests (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    stranger_trip_id UUID NOT NULL REFERENCES stranger_trips(id) ON DELETE CASCADE,
    requester_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    note VARCHAR(250),
    status VARCHAR(16) NOT NULL DEFAULT 'PENDING' CHECK (status IN ('PENDING', 'ACCEPTED', 'DECLINED', 'BLOCKED')),
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    UNIQUE (stranger_trip_id, requester_id)
);

CREATE INDEX IF NOT EXISTS idx_stranger_trip_requests_trip_status ON stranger_trip_requests(stranger_trip_id, status);
CREATE INDEX IF NOT EXISTS idx_stranger_trip_requests_requester ON stranger_trip_requests(requester_id, status);

CREATE TABLE IF NOT EXISTS stranger_trip_reports (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    stranger_trip_id UUID NOT NULL REFERENCES stranger_trips(id) ON DELETE CASCADE,
    reporter_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    reason VARCHAR(400) NOT NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_stranger_trip_reports_trip ON stranger_trip_reports(stranger_trip_id);

-- Extend chat_messages to support isolated STRANGER_TRIP rooms (AES-256-GCM encrypted body)
ALTER TABLE chat_messages
    ADD COLUMN IF NOT EXISTS stranger_trip_id UUID REFERENCES stranger_trips(id) ON DELETE CASCADE;

ALTER TABLE chat_messages
    DROP CONSTRAINT IF EXISTS chat_messages_room_type_check;

ALTER TABLE chat_messages
    ADD CONSTRAINT chat_messages_room_type_check CHECK (room_type IN ('TRIP', 'DM', 'STRANGER_TRIP'));

CREATE INDEX IF NOT EXISTS idx_chat_messages_stranger_trip ON chat_messages(stranger_trip_id, created_at)
    WHERE room_type = 'STRANGER_TRIP';

