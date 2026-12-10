-- Text messages in a channel. Ordered by (created_at, id); id breaks ties
-- between messages saved in the same microsecond.
CREATE TABLE messages (
    id         UUID PRIMARY KEY,
    channel_id UUID          NOT NULL REFERENCES channels (id) ON DELETE CASCADE,
    author_id  UUID          NOT NULL REFERENCES users (id) ON DELETE CASCADE,
    content    VARCHAR(4000) NOT NULL,
    created_at TIMESTAMPTZ   NOT NULL,
    updated_at TIMESTAMPTZ   NOT NULL,
    edited_at  TIMESTAMPTZ
);
-- History is read newest-first per channel, a page at a time.
CREATE INDEX idx_messages_channel_created_id ON messages (channel_id, created_at DESC, id DESC);
CREATE INDEX idx_messages_author_id ON messages (author_id);
