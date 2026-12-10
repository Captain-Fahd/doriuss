-- End-to-end encryption keys for calls: one per server, shared by its voice channels.
-- Clients encrypt media with it, so the media server only relays ciphertext. It is replaced
-- (generation + 1) whenever someone leaves the server, so they can't decrypt later calls.
CREATE TABLE voice_keys (
    server_id  UUID        PRIMARY KEY REFERENCES servers (id) ON DELETE CASCADE,
    generation INT         NOT NULL,
    secret     VARCHAR(64) NOT NULL,
    rotated_at TIMESTAMPTZ NOT NULL
);
