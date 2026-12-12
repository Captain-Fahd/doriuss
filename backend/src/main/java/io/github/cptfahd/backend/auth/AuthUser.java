package io.github.cptfahd.backend.auth;

import org.springframework.security.core.GrantedAuthority;
import org.springframework.security.core.userdetails.UserDetails;

import java.util.Collection;
import java.util.List;
import java.util.UUID;

/**
 * The authenticated principal stored in the SecurityContext.
 * Spring's "username" here is the email, since that is what users log in with.
 * Read it in controllers with {@code @AuthenticationPrincipal AuthUser user}.
 *
 * @param sessionId the signed-in device the request came from; null only while logging in
 */
public record AuthUser(UUID id, String username, String displayName, String email, String passwordHash,
                       UUID sessionId) implements UserDetails {

    public static AuthUser from(User user) {
        return from(user, null);
    }

    public static AuthUser from(User user, UUID sessionId) {
        return new AuthUser(user.getId(), user.getUsername(), user.getDisplayName(), user.getEmail(),
                user.getPasswordHash(), sessionId);
    }

    @Override
    public String getUsername() {
        return email;
    }

    @Override
    public String getPassword() {
        return passwordHash;
    }

    @Override
    public Collection<? extends GrantedAuthority> getAuthorities() {
        return List.of(); // roles are per server (Membership), not global
    }

    @Override
    public String toString() {
        return "AuthUser[id=" + id + ", username=" + username + "]"; // keep the hash out of logs
    }
}
