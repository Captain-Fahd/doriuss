package io.github.cptfahd.backend.auth.dto;

import io.github.cptfahd.backend.auth.AuthUser;

import java.util.UUID;

/** Reply to a successful login: the tokens plus enough profile to skip a /me call. */
public record AuthResponse(String accessToken, String refreshToken, long expiresIn,
                           UUID id, String username, String displayName, String email) {

    public static AuthResponse of(TokenResponse tokens, AuthUser user) {
        return new AuthResponse(tokens.accessToken(), tokens.refreshToken(), tokens.expiresIn(),
                user.id(), user.username(), user.displayName(), user.email());
    }
}
