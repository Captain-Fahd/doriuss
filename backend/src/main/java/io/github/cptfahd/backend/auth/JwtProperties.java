package io.github.cptfahd.backend.auth;

import org.springframework.boot.context.properties.ConfigurationProperties;

import java.time.Duration;

/**
 * JWT settings, bound from {@code app.jwt.*}.
 *
 * @param secret     HMAC-SHA256 signing key; at least 32 bytes. Comes from the JWT_SECRET env var.
 * @param expiration how long an access token is valid (Phase 1: 7 days, no refresh tokens).
 */
@ConfigurationProperties(prefix = "app.jwt")
public record JwtProperties(String secret, Duration expiration) {
}
