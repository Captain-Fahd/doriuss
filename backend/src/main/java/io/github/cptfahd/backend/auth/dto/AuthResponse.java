package io.github.cptfahd.backend.auth.dto;

import io.github.cptfahd.backend.auth.AuthUser;

import java.util.UUID;

/** Reply to a successful login: the bearer token plus enough profile to skip a /me call. */
public record AuthResponse(String token, UUID id, String username, String displayName, String email) {

    public static AuthResponse of(String token, AuthUser user) {
        return new AuthResponse(token, user.id(), user.username(), user.displayName(), user.email());
    }
}
