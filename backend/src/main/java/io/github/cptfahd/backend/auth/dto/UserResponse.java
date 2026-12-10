package io.github.cptfahd.backend.auth.dto;

import io.github.cptfahd.backend.auth.User;

import java.time.OffsetDateTime;
import java.util.UUID;

/** Public view of a user. Never carries the password hash. */
public record UserResponse(UUID id, String username, String displayName, String email, OffsetDateTime createdAt) {

    public static UserResponse from(User user) {
        return new UserResponse(
                user.getId(),
                user.getUsername(),
                user.getDisplayName(),
                user.getEmail(),
                user.getCreatedAt()
        );
    }
}
