package io.github.cptfahd.backend.servers;

import java.util.UUID;

/**
 * Published inside the creating transaction, so listeners that write (e.g. default channels)
 * commit or roll back together with the server.
 */
public record ServerCreatedEvent(UUID serverId, UUID ownerId) {
}
