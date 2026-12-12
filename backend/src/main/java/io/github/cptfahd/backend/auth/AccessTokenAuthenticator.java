package io.github.cptfahd.backend.auth;

import io.jsonwebtoken.JwtException;
import lombok.RequiredArgsConstructor;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.stereotype.Component;
import org.springframework.transaction.annotation.Transactional;

import java.time.Clock;
import java.time.OffsetDateTime;
import java.util.Optional;

/**
 * Turns a bearer token into the signed-in user, for REST requests and STOMP CONNECT alike. A token is
 * accepted only if its signature and expiry are good <em>and</em> its session is still active, so
 * revoking a session (logout, "sign out other devices", a password change) takes effect at once.
 */
@Component
@RequiredArgsConstructor
public class AccessTokenAuthenticator {

    private static final Logger log = LoggerFactory.getLogger(AccessTokenAuthenticator.class);

    private final JwtService jwtService;
    private final SessionRepository sessions;
    private final Clock clock;

    @Transactional(readOnly = true)
    public Optional<AuthUser> authenticate(String token) {
        try {
            JwtService.AccessToken claims = jwtService.parseAccessToken(token);
            return sessions.findActiveUser(claims.sessionId(), claims.userId(), OffsetDateTime.now(clock))
                    .map(user -> AuthUser.from(user, claims.sessionId()));
        } catch (JwtException | IllegalArgumentException e) {
            log.debug("Rejected bearer token: {}", e.getMessage());
            return Optional.empty();
        }
    }
}
