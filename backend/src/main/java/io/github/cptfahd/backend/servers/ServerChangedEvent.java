package io.github.cptfahd.backend.servers;

import java.util.UUID;

/**
 * Something members of a server see changed. Published inside the changing transaction; the realtime
 * layer tells subscribers after commit, and clients refetch what changed.
 */
public record ServerChangedEvent(UUID serverId, Kind kind) {
    public enum Kind {
        /** Name or invite code. */
        SERVER_UPDATED,
        SERVER_DELETED,
        /** A channel was created, renamed or deleted. */
        CHANNELS,
        /** Someone joined or left. */
        MEMBERS
    }
}
