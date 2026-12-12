package io.github.cptfahd.backend.channels;

import java.util.UUID;

/** Published inside the deleting transaction; voice ends the channel's call after it commits. */
public record ChannelDeletedEvent(UUID serverId, UUID channelId, ChannelType type) {
}
