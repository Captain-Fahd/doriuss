package io.github.cptfahd.backend.servers;

import java.util.UUID;

/** Published inside the transaction that removes a member, so listeners can act in the same transaction. */
public record MemberLeftEvent(UUID serverId, UUID userId) {
}
