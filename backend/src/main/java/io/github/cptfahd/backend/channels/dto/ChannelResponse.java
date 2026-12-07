package io.github.cptfahd.backend.channels.dto;

import io.github.cptfahd.backend.channels.Channel;
import io.github.cptfahd.backend.channels.ChannelType;

import java.time.OffsetDateTime;
import java.util.UUID;

public record ChannelResponse(UUID id, UUID serverId, String name, ChannelType type, int position,
                              OffsetDateTime createdAt) {

    public static ChannelResponse from(Channel channel) {
        return new ChannelResponse(channel.getId(), channel.getServer().getId(), channel.getName(),
                channel.getType(), channel.getPosition(), channel.getCreatedAt());
    }
}
