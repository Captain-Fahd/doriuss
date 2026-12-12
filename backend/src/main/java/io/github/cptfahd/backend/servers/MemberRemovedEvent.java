package io.github.cptfahd.backend.servers;

import java.util.UUID;

/**
 * Someone was removed from a server by its owner or an admin (not when they leave). Published with
 * {@link MemberLeftEvent}; this one also tells the removed user, who can no longer hear the server.
 */
public record MemberRemovedEvent(UUID serverId, UUID userId) {
}
