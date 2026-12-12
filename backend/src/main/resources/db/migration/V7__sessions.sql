-- One row per signed-in device. The access token (a short-lived JWT) names its session, and the
-- session must still be active for the token to work, so revoking a row signs that device out at once.
-- The refresh token itself is never stored, only its SHA-256 (hex). previous_hash is the token it
-- replaced: if that one is ever presented again, the token was copied, and the session is revoked.
CREATE TABLE sessions (
    id            UUID PRIMARY KEY,
    user_id       UUID         NOT NULL REFERENCES users (id) ON DELETE CASCADE,
    refresh_hash  VARCHAR(64)  NOT NULL UNIQUE,
    previous_hash VARCHAR(64),
    device_name   VARCHAR(100) NOT NULL,
    last_ip       VARCHAR(45),
    created_at    TIMESTAMPTZ  NOT NULL,
    last_used_at  TIMESTAMPTZ  NOT NULL,
    expires_at    TIMESTAMPTZ  NOT NULL,
    revoked_at    TIMESTAMPTZ
);
CREATE INDEX idx_sessions_user_id ON sessions (user_id);
CREATE INDEX idx_sessions_previous_hash ON sessions (previous_hash);
