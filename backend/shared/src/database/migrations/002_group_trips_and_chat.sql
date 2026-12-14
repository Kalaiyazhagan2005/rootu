-- =========================================================================
-- ROOTU DATABASE MIGRATION (002): GROUP TRIPS, FRIENDSHIPS & CHAT
-- =========================================================================

-- 1. ADD UNIQUE USERNAME HANDLE FOR INSTAGRAM-STYLE SEARCH & DISPLAY
ALTER TABLE users ADD COLUMN IF NOT EXISTS username VARCHAR(32);
CREATE UNIQUE INDEX IF NOT EXISTS idx_users_username_lower
    ON users (LOWER(username))
    WHERE username IS NOT NULL;

-- 2. EXTEND TRIPS FOR GROUP DESTINATION, DESCRIPTION & EXPIRING INVITES
ALTER TABLE trips ADD COLUMN IF NOT EXISTS destination_name VARCHAR(255);
ALTER TABLE trips ADD COLUMN IF NOT EXISTS description TEXT;
ALTER TABLE trips ADD COLUMN IF NOT EXISTS invite_expires_at TIMESTAMPTZ;

CREATE INDEX IF NOT EXISTS idx_trips_join_code ON trips(join_code);

-- Normalize legacy CREATOR role to ADMIN for uniform multi-admin permissions
UPDATE trip_members SET role = 'ADMIN' WHERE role = 'CREATOR';

-- 3. FRIENDSHIPS (INSTAGRAM-STYLE FRIEND / REQUEST GRAPH)
CREATE TABLE IF NOT EXISTS friendships (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    requester_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    addressee_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    status VARCHAR(20) NOT NULL DEFAULT 'PENDING',
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    UNIQUE (requester_id, addressee_id),
    CHECK (requester_id <> addressee_id)
);

CREATE INDEX IF NOT EXISTS idx_friendships_requester ON friendships(requester_id, status);
CREATE INDEX IF NOT EXISTS idx_friendships_addressee ON friendships(addressee_id, status);

-- 4. CHAT MESSAGES (GROUP TRIP ROOMS & 1-TO-1 FRIEND DMs)
CREATE TABLE IF NOT EXISTS chat_messages (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    room_type VARCHAR(16) NOT NULL,
    trip_id UUID REFERENCES trips(id) ON DELETE CASCADE,
    dm_pair_key VARCHAR(80),
    sender_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    message_type VARCHAR(20) NOT NULL DEFAULT 'TEXT',
    body TEXT NOT NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    CHECK (room_type IN ('TRIP', 'DM'))
);

CREATE INDEX IF NOT EXISTS idx_chat_messages_trip
    ON chat_messages(trip_id, created_at DESC)
    WHERE trip_id IS NOT NULL;

CREATE INDEX IF NOT EXISTS idx_chat_messages_dm
    ON chat_messages(dm_pair_key, created_at DESC)
    WHERE dm_pair_key IS NOT NULL;

