package io.github.cptfahd.backend.voice;

import io.github.cptfahd.backend.common.ApiException;
import io.jsonwebtoken.Claims;
import io.jsonwebtoken.JwtException;
import io.jsonwebtoken.Jwts;
import io.jsonwebtoken.security.Keys;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.http.HttpStatus;
import org.springframework.stereotype.Component;

import javax.crypto.SecretKey;
import java.nio.charset.StandardCharsets;
import java.security.MessageDigest;
import java.security.NoSuchAlgorithmException;
import java.time.Clock;
import java.time.Instant;
import java.util.Base64;
import java.util.Date;
import java.util.List;
import java.util.Map;
import java.util.UUID;

/**
 * The backend's half of LiveKit's security model: it signs short-lived join tokens scoped to one room,
 * and checks that webhooks really come from LiveKit. Both use HS256 with the API secret, so no SDK is needed.
 *
 * @see <a href="https://docs.livekit.io/home/get-started/authentication/">LiveKit authentication</a>
 */
@Component
public class LiveKitTokens {

    private static final int MIN_SECRET_BYTES = 32;

    private final LiveKitProperties properties;
    private final SecretKey key;
    private final Clock clock;

    @Autowired
    public LiveKitTokens(LiveKitProperties properties) {
        this(properties, Clock.systemUTC());
    }

    LiveKitTokens(LiveKitProperties properties, Clock clock) {
        this.properties = properties;
        this.clock = clock;
        if (!properties.configured()) {
            this.key = null;
            return;
        }
        byte[] secret = properties.apiSecret().getBytes(StandardCharsets.UTF_8);
        if (secret.length < MIN_SECRET_BYTES) {
            throw new IllegalStateException(
                    "app.livekit.api-secret must be at least " + MIN_SECRET_BYTES + " bytes, got " + secret.length);
        }
        this.key = Keys.hmacShaKeyFor(secret);
    }

    /** A token that lets {@code userId} join {@code room}, publish their microphone, camera and screen, and see and hear everyone. */
    public String joinToken(UUID userId, String displayName, String room) {
        requireConfigured();
        Instant now = clock.instant();
        Map<String, Object> grant = Map.of(
                "room", room,
                "roomJoin", true,
                "canSubscribe", true,
                "canPublish", true,
                "canPublishData", false, // nothing uses data messages; grant only what calls need
                "canPublishSources", List.of("microphone", "camera", "screen_share", "screen_share_audio"));
        return Jwts.builder()
                .issuer(properties.apiKey())
                .subject(userId.toString())
                .id(UUID.randomUUID().toString())
                .claim("name", displayName)
                .claim("video", grant)
                .notBefore(Date.from(now))
                .expiration(Date.from(now.plus(properties.tokenTtl())))
                .signWith(key, Jwts.SIG.HS256)
                .compact();
    }

    /**
     * A one-minute token for LiveKit's server API, allowed to manage {@code room}: remove participants
     * ({@code roomAdmin}) and delete it ({@code roomCreate}).
     */
    public String serverApiToken(String room) {
        requireConfigured();
        Instant now = clock.instant();
        return Jwts.builder()
                .issuer(properties.apiKey())
                .id(UUID.randomUUID().toString())
                .claim("video", Map.of("room", room, "roomAdmin", true, "roomCreate", true))
                .notBefore(Date.from(now))
                .expiration(Date.from(now.plusSeconds(60)))
                .signWith(key, Jwts.SIG.HS256)
                .compact();
    }

    public boolean configured() {
        return key != null;
    }

    /**
     * Checks a webhook's {@code Authorization} header: an unexpired token signed with our secret, issued for
     * our key, whose {@code sha256} claim is the base64 SHA-256 of the exact body.
     *
     * @throws ApiException 401 if any of that doesn't hold
     */
    public void verifyWebhook(String authorization, String body) {
        requireConfigured();
        if (authorization == null || authorization.isBlank()) throw unauthorized();
        String token = authorization.startsWith("Bearer ") ? authorization.substring(7) : authorization;
        Claims claims;
        try {
            claims = Jwts.parser()
                    .verifyWith(key)
                    .requireIssuer(properties.apiKey())
                    .clock(() -> Date.from(clock.instant()))
                    .build()
                    .parseSignedClaims(token)
                    .getPayload();
        } catch (JwtException | IllegalArgumentException e) {
            throw unauthorized();
        }
        // LiveKit's tokens always expire; one that doesn't could be replayed forever.
        if (claims.getExpiration() == null) throw unauthorized();
        String expected = sha256(body);
        Object actual = claims.get("sha256");
        if (!(actual instanceof String s)
                || !MessageDigest.isEqual(expected.getBytes(StandardCharsets.UTF_8), s.getBytes(StandardCharsets.UTF_8))) {
            throw unauthorized();
        }
    }

    static String sha256(String body) {
        try {
            byte[] digest = MessageDigest.getInstance("SHA-256").digest(body.getBytes(StandardCharsets.UTF_8));
            return Base64.getEncoder().encodeToString(digest);
        } catch (NoSuchAlgorithmException e) {
            throw new IllegalStateException(e);
        }
    }

    private void requireConfigured() {
        if (key == null) {
            throw new ApiException(HttpStatus.SERVICE_UNAVAILABLE, "voice", "isn't set up on this server");
        }
    }

    private static ApiException unauthorized() {
        return new ApiException(HttpStatus.UNAUTHORIZED, "webhook", "signature is invalid");
    }
}
