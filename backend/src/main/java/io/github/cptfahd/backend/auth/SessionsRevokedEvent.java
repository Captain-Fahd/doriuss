package io.github.cptfahd.backend.auth;

import java.util.List;
import java.util.UUID;

/**
 * Sessions were revoked. Published inside the revoking transaction; after it commits, the realtime layer
 * closes those devices' live connections (their access tokens already stop working on the next request).
 */
public record SessionsRevokedEvent(List<UUID> sessionIds) {
}
