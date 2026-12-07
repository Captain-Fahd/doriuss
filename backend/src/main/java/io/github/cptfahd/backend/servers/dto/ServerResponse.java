package io.github.cptfahd.backend.servers.dto;

import io.github.cptfahd.backend.servers.Server;

import java.time.OffsetDateTime;
import java.util.UUID;

/** Any member may see the invite code, as in Discord's default permissions. */
public record ServerResponse(UUID id, String name, UUID ownerId, String iconUrl, String inviteCode,
                             OffsetDateTime createdAt) {

    public static ServerResponse from(Server server) {
        return new ServerResponse(
                server.getId(),
                server.getName(),
                server.getOwner().getId(), // reading the id doesn't load the lazy owner
                server.getIconUrl(),
                server.getInviteCode(),
                server.getCreatedAt()
        );
    }
}
