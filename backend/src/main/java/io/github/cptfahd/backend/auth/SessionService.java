package io.github.cptfahd.backend.auth;

import io.github.cptfahd.backend.auth.dto.SessionResponse;
import io.github.cptfahd.backend.auth.dto.TokenResponse;
import io.github.cptfahd.backend.common.ApiException;
import lombok.RequiredArgsConstructor;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.context.ApplicationEventPublisher;
import org.springframework.http.HttpStatus;
import org.springframework.scheduling.annotation.Scheduled;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.time.Clock;
import java.time.Duration;
import java.time.OffsetDateTime;
import java.util.List;
import java.util.UUID;

/**
 * Signed-in devices. Logging in starts a session and returns a short-lived access token plus a refresh
 * token; refreshing swaps the refresh token for a new one each time (rotation), and a refresh token that
 * was already swapped coming back means it was stolen, so the whole session is revoked.
 */
@Service
@RequiredArgsConstructor
@Transactional
public class SessionService {

    private static final Logger log = LoggerFactory.getLogger(SessionService.class);
    private static final int MAX_DEVICE_NAME = 100;

    private final SessionRepository sessions;
    private final UserRepository users;
    private final JwtService jwtService;
    private final JwtProperties properties;
    private final ApplicationEventPublisher events;
    private final Clock clock;

    /** A new session for a user who just proved who they are. */
    public TokenResponse start(UUID userId, String deviceName, String ip) {
        OffsetDateTime now = now();
        String refreshToken = RefreshTokens.generate();
        AuthSession session = sessions.save(AuthSession.builder()
                .user(users.getReferenceById(userId))
                .refreshHash(RefreshTokens.hash(refreshToken))
                .deviceName(cleanDeviceName(deviceName))
                .lastIp(ip)
                .createdAt(now)
                .lastUsedAt(now)
                .expiresAt(now.plus(properties.refreshExpiration()))
                .build());
        return tokens(userId, session.getId(), refreshToken);
    }

    /**
     * Swaps a refresh token for a new access and refresh token.
     *
     * @throws ApiException 401 if the token is unknown, expired, revoked or was already used
     */
    @Transactional(noRollbackFor = ApiException.class) // a detected reuse must stay revoked
    public TokenResponse refresh(String refreshToken, String ip) {
        String hash = RefreshTokens.hash(refreshToken);
        OffsetDateTime now = now();
        AuthSession session = sessions.findByRefreshHash(hash).orElse(null);
        if (session == null) {
            sessions.findByPreviousHash(hash).filter(s -> s.isActive(now)).ifPresent(stolen -> {
                log.warn("Refresh token reused for session {}; revoking it", stolen.getId());
                revoke(stolen, now);
            });
            throw expired();
        }
        if (!session.isActive(now)) throw expired();

        String next = RefreshTokens.generate();
        session.setPreviousHash(hash);
        session.setRefreshHash(RefreshTokens.hash(next));
        session.setLastUsedAt(now);
        session.setLastIp(ip);
        session.setExpiresAt(now.plus(properties.refreshExpiration()));
        return tokens(session.getUser().getId(), session.getId(), next);
    }

    /** Ends the session the refresh token belongs to. Unknown tokens are ignored: the device is signed out either way. */
    public void logout(String refreshToken) {
        sessions.findByRefreshHash(RefreshTokens.hash(refreshToken))
                .filter(s -> s.isActive(now()))
                .ifPresent(s -> revoke(s, now()));
    }

    @Transactional(readOnly = true)
    public List<SessionResponse> list(UUID userId, UUID currentSessionId) {
        return sessions.findActiveByUserId(userId, now()).stream()
                .map(s -> SessionResponse.from(s, s.getId().equals(currentSessionId)))
                .toList();
    }

    /** Signs one of the user's devices out. Other users' sessions are 404, like ones that don't exist. */
    public void revoke(UUID userId, UUID sessionId) {
        AuthSession session = sessions.findById(sessionId)
                .filter(s -> s.getUser().getId().equals(userId) && s.isActive(now()))
                .orElseThrow(() -> ApiException.notFound("session"));
        revoke(session, now());
    }

    /** Signs out every device of the user but {@code keep} (null: all of them). */
    public void revokeAllExcept(UUID userId, UUID keep) {
        OffsetDateTime now = now();
        List<AuthSession> others = sessions.findActiveByUserId(userId, now).stream()
                .filter(s -> !s.getId().equals(keep))
                .toList();
        others.forEach(s -> s.setRevokedAt(now));
        if (!others.isEmpty()) {
            events.publishEvent(new SessionsRevokedEvent(others.stream().map(AuthSession::getId).toList()));
        }
    }

    /** Daily: forget sessions that can no longer be used. A week's grace keeps recent ones for reuse checks. */
    @Scheduled(cron = "0 17 4 * * *")
    public void purge() {
        int removed = sessions.deleteDeadBefore(now().minus(Duration.ofDays(7)));
        if (removed > 0) log.info("Removed {} old sessions", removed);
    }

    private void revoke(AuthSession session, OffsetDateTime now) {
        session.setRevokedAt(now);
        events.publishEvent(new SessionsRevokedEvent(List.of(session.getId())));
    }

    private TokenResponse tokens(UUID userId, UUID sessionId, String refreshToken) {
        return new TokenResponse(jwtService.generateToken(userId, sessionId), refreshToken,
                jwtService.expiration().toSeconds());
    }

    private OffsetDateTime now() {
        return OffsetDateTime.now(clock);
    }

    private static String cleanDeviceName(String name) {
        String trimmed = name == null ? "" : name.strip().replaceAll("\\p{Cntrl}", "");
        if (trimmed.isEmpty()) return "Unknown device";
        return trimmed.length() > MAX_DEVICE_NAME ? trimmed.substring(0, MAX_DEVICE_NAME) : trimmed;
    }

    private static ApiException expired() {
        return new ApiException(HttpStatus.UNAUTHORIZED, "session", "has ended; log in again");
    }
}
