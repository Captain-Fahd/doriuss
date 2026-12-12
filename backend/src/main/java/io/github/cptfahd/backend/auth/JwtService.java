package io.github.cptfahd.backend.auth;

import io.jsonwebtoken.Claims;
import io.jsonwebtoken.JwtException;
import io.jsonwebtoken.Jwts;
import io.jsonwebtoken.security.Keys;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.stereotype.Service;

import javax.crypto.SecretKey;
import java.nio.charset.StandardCharsets;
import java.time.Clock;
import java.time.Duration;
import java.time.Instant;
import java.util.Date;
import java.util.UUID;

/**
 * Issues and verifies HS256-signed access tokens. The subject is the user's UUID and {@code sid} names the
 * {@link AuthSession} the token belongs to; {@link AccessTokenAuthenticator} also checks that session.
 */
@Service
public class JwtService {

    private static final int MIN_SECRET_BYTES = 32; // 256 bits, required for HS256

    private final SecretKey key;
    private final Duration expiration;
    private final Clock clock;

    @Autowired
    public JwtService(JwtProperties properties) {
        this(properties, Clock.systemUTC());
    }

    JwtService(JwtProperties properties, Clock clock) {
        if (properties.secret() == null || properties.secret().isBlank()) {
            throw new IllegalStateException("app.jwt.secret is not set (export JWT_SECRET)");
        }
        byte[] secretBytes = properties.secret().getBytes(StandardCharsets.UTF_8);
        if (secretBytes.length < MIN_SECRET_BYTES) {
            throw new IllegalStateException(
                    "app.jwt.secret must be at least " + MIN_SECRET_BYTES + " bytes, got " + secretBytes.length);
        }
        this.key = Keys.hmacShaKeyFor(secretBytes);
        this.expiration = properties.expiration();
        this.clock = clock;
    }

    /** The claims an access token is trusted for, once its signature and expiry check out. */
    public record AccessToken(UUID userId, UUID sessionId) {
    }

    static final String SESSION_CLAIM = "sid";

    public String generateToken(UUID userId, UUID sessionId) {
        Instant now = clock.instant();
        return Jwts.builder()
                .subject(userId.toString())
                .claim(SESSION_CLAIM, sessionId.toString())
                .issuedAt(Date.from(now))
                .expiration(Date.from(now.plus(expiration)))
                .signWith(key, Jwts.SIG.HS256)
                .compact();
    }

    /**
     * Verifies the signature and expiry and returns the claims.
     *
     * @throws JwtException if the token is malformed, tampered with, or expired
     */
    public Claims parseToken(String token) {
        return Jwts.parser()
                .verifyWith(key)
                .clock(() -> Date.from(clock.instant()))
                .build()
                .parseSignedClaims(token)
                .getPayload();
    }

    /** How long a new access token lasts. */
    public Duration expiration() {
        return expiration;
    }

    /**
     * Verifies the token and returns its user and session.
     *
     * @throws JwtException if it is invalid, expired, or lacks either id (e.g. a token from before sessions)
     */
    public AccessToken parseAccessToken(String token) {
        Claims claims = parseToken(token);
        try {
            return new AccessToken(UUID.fromString(claims.getSubject()),
                    UUID.fromString(claims.get(SESSION_CLAIM, String.class)));
        } catch (IllegalArgumentException | NullPointerException e) {
            throw new io.jsonwebtoken.MalformedJwtException("Token lacks a user or session id");
        }
    }
}
