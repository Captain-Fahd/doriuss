package io.github.cptfahd.backend.realtime;

import io.github.cptfahd.backend.auth.AuthUser;
import org.springframework.security.core.Authentication;

import java.security.Principal;
import java.util.Optional;
import java.util.UUID;

/** Reads the {@link AuthUser} that {@link StompAuthInterceptor} put on the STOMP session. */
public final class StompUsers {

    private StompUsers() {
    }

    public static Optional<AuthUser> user(Principal principal) {
        if (principal instanceof Authentication auth && auth.getPrincipal() instanceof AuthUser user) {
            return Optional.of(user);
        }
        return Optional.empty();
    }

    public static Optional<UUID> id(Principal principal) {
        return user(principal).map(AuthUser::id);
    }
}
