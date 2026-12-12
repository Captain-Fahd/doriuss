package io.github.cptfahd.backend.auth;

import io.jsonwebtoken.ExpiredJwtException;
import io.jsonwebtoken.JwtException;
import io.jsonwebtoken.security.SignatureException;
import org.junit.jupiter.api.Test;

import java.time.Clock;
import java.time.Duration;
import java.time.Instant;
import java.time.ZoneOffset;
import java.util.UUID;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

class JwtServiceTest {

    private static final String SECRET = "test-secret-test-secret-test-secret-0123456789";
    private static final Instant NOW = Instant.parse("2026-01-01T00:00:00Z");

    private static JwtService serviceAt(Instant instant) {
        return new JwtService(new JwtProperties(SECRET, Duration.ofDays(7), Duration.ofDays(30)), Clock.fixed(instant, ZoneOffset.UTC));
    }

    @Test
    void generatedTokenRoundTripsUserSessionAndTimestamps() {
        JwtService jwt = serviceAt(NOW);
        UUID userId = UUID.randomUUID();
        UUID sessionId = UUID.randomUUID();

        String token = jwt.generateToken(userId, sessionId);

        assertThat(token.split("\\.")).hasSize(3);
        var claims = jwt.parseToken(token);
        assertThat(claims.getSubject()).isEqualTo(userId.toString());
        assertThat(claims.getIssuedAt().toInstant()).isEqualTo(NOW);
        assertThat(claims.getExpiration().toInstant()).isEqualTo(NOW.plus(Duration.ofDays(7)));
        assertThat(jwt.parseAccessToken(token)).isEqualTo(new JwtService.AccessToken(userId, sessionId));
    }

    @Test
    void tokenWithoutSessionIsNotAnAccessToken() {
        JwtService jwt = serviceAt(NOW);
        String legacy = io.jsonwebtoken.Jwts.builder()
                .subject(UUID.randomUUID().toString())
                .expiration(java.util.Date.from(NOW.plus(Duration.ofDays(1))))
                .signWith(io.jsonwebtoken.security.Keys.hmacShaKeyFor(SECRET.getBytes()))
                .compact();

        assertThatThrownBy(() -> jwt.parseAccessToken(legacy)).isInstanceOf(JwtException.class);
    }

    @Test
    void accessTokensDefaultToFifteenMinutes() {
        assertThat(new JwtProperties(SECRET, null, null).expiration()).isEqualTo(Duration.ofMinutes(15));
    }

    @Test
    void expiredTokenIsRejected() {
        String token = serviceAt(NOW).generateToken(UUID.randomUUID(), UUID.randomUUID());

        JwtService eightDaysLater = serviceAt(NOW.plus(Duration.ofDays(8)));

        assertThatThrownBy(() -> eightDaysLater.parseToken(token)).isInstanceOf(ExpiredJwtException.class);
    }

    @Test
    void tokenSignedWithAnotherKeyIsRejected() {
        JwtService other = new JwtService(
                new JwtProperties("another-secret-another-secret-another-secret", Duration.ofDays(7), null),
                Clock.fixed(NOW, ZoneOffset.UTC));
        String foreignToken = other.generateToken(UUID.randomUUID(), UUID.randomUUID());

        assertThatThrownBy(() -> serviceAt(NOW).parseToken(foreignToken)).isInstanceOf(SignatureException.class);
    }

    @Test
    void tamperedTokenIsRejected() {
        JwtService jwt = serviceAt(NOW);
        String token = jwt.generateToken(UUID.randomUUID(), UUID.randomUUID());
        String[] parts = token.split("\\.");
        String forgedPayload = java.util.Base64.getUrlEncoder().withoutPadding()
                .encodeToString(("{\"sub\":\"" + UUID.randomUUID() + "\",\"exp\":9999999999}").getBytes());
        String tampered = parts[0] + "." + forgedPayload + "." + parts[2];

        assertThatThrownBy(() -> jwt.parseToken(tampered)).isInstanceOf(JwtException.class);
    }

    @Test
    void garbageIsRejected() {
        assertThatThrownBy(() -> serviceAt(NOW).parseToken("not-a-jwt")).isInstanceOf(JwtException.class);
    }

    @Test
    void shortOrMissingSecretFailsFast() {
        assertThatThrownBy(() -> new JwtService(new JwtProperties("too-short", Duration.ofDays(7), null)))
                .isInstanceOf(IllegalStateException.class);
        assertThatThrownBy(() -> new JwtService(new JwtProperties("", Duration.ofDays(7), null)))
                .isInstanceOf(IllegalStateException.class);
    }
}
