package io.github.cptfahd.backend.auth.dto;

import io.github.cptfahd.backend.auth.AuthSession;

import java.time.OffsetDateTime;
import java.util.UUID;

/** A signed-in device, as its owner sees it. {@code current} is the device asking. */
public record SessionResponse(UUID id, String deviceName, String lastIp, OffsetDateTime createdAt,
                              OffsetDateTime lastUsedAt, boolean current) {

    public static SessionResponse from(AuthSession session, boolean current) {
        return new SessionResponse(session.getId(), session.getDeviceName(), session.getLastIp(),
                session.getCreatedAt(), session.getLastUsedAt(), current);
    }
}
