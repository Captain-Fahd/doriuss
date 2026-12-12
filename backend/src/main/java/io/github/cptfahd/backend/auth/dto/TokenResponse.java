package io.github.cptfahd.backend.auth.dto;

/**
 * A fresh pair of tokens.
 *
 * @param accessToken  the bearer token for API calls and the WebSocket; short-lived
 * @param refreshToken swaps for the next pair at {@code POST /api/v1/auth/refresh}; single use
 * @param expiresIn    seconds until the access token expires
 */
public record TokenResponse(String accessToken, String refreshToken, long expiresIn) {
}
