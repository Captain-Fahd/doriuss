-- One-time codes for resetting a forgotten password, sent by email. Only the SHA-256 (hex) of the
-- code is stored. A code works once, for 30 minutes; asking again replaces the user's earlier codes.
CREATE TABLE password_resets (
    id         UUID PRIMARY KEY,
    user_id    UUID        NOT NULL REFERENCES users (id) ON DELETE CASCADE,
    code_hash  VARCHAR(64) NOT NULL UNIQUE,
    created_at TIMESTAMPTZ NOT NULL,
    expires_at TIMESTAMPTZ NOT NULL,
    used_at    TIMESTAMPTZ
);
CREATE INDEX idx_password_resets_user_id ON password_resets (user_id);
