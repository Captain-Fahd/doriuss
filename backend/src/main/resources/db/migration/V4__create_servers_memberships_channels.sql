CREATE TABLE servers (
    id          UUID PRIMARY KEY,
    name        VARCHAR(100)  NOT NULL,
    owner_id    UUID          NOT NULL REFERENCES users (id),
    icon_url    VARCHAR(2048),
    invite_code VARCHAR(16)   NOT NULL UNIQUE,
    created_at  TIMESTAMPTZ   NOT NULL,
    updated_at  TIMESTAMPTZ   NOT NULL
);
CREATE INDEX idx_servers_owner_id ON servers (owner_id);

-- Which user belongs to which server, and with what role. Roles/permissions
-- proper arrive later; the role column is where they will hang off.
CREATE TABLE memberships (
    id         UUID PRIMARY KEY,
    server_id  UUID        NOT NULL REFERENCES servers (id) ON DELETE CASCADE,
    user_id    UUID        NOT NULL REFERENCES users (id) ON DELETE CASCADE,
    role       VARCHAR(16) NOT NULL CHECK (role IN ('OWNER', 'ADMIN', 'MEMBER')),
    created_at TIMESTAMPTZ NOT NULL,
    updated_at TIMESTAMPTZ NOT NULL,
    CONSTRAINT uq_memberships_server_user UNIQUE (server_id, user_id)
);
CREATE INDEX idx_memberships_user_id ON memberships (user_id);

CREATE TABLE channels (
    id         UUID PRIMARY KEY,
    server_id  UUID         NOT NULL REFERENCES servers (id) ON DELETE CASCADE,
    name       VARCHAR(100) NOT NULL,
    type       VARCHAR(16)  NOT NULL CHECK (type IN ('TEXT', 'VOICE')),
    position   INTEGER      NOT NULL,
    created_at TIMESTAMPTZ  NOT NULL,
    updated_at TIMESTAMPTZ  NOT NULL
);
CREATE INDEX idx_channels_server_id_position ON channels (server_id, position);
