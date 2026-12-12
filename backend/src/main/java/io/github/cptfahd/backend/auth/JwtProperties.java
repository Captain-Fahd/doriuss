package io.github.cptfahd.backend.auth;

import org.springframework.boot.context.properties.ConfigurationProperties;

import java.time.Duration;

/**
 * JWT settings, bound from {@code app.jwt.*}.
 *
 * @param secret     HMAC-SHA256 signing key; at least 32 bytes. Comes from the JWT_SECRET env var.
 * @param expiration        how long an access token is valid; short, since a device renews it with its refresh token
 * @param refreshExpiration how long a session lasts without being used; each refresh starts it again
 */
@ConfigurationProperties(prefix = "app.jwt")
public record JwtProperties(String secret, Duration expiration, Duration refreshExpiration) {

    public JwtProperties {
        if (expiration == null) expiration = Duration.ofMinutes(15);
        if (refreshExpiration == null) refreshExpiration = Duration.ofDays(30);
    }
}
