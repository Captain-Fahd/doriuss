package io.github.cptfahd.backend.auth;

import io.github.cptfahd.backend.auth.dto.AuthResponse;
import io.github.cptfahd.backend.auth.dto.ChangePasswordRequest;
import io.github.cptfahd.backend.auth.dto.LoginRequest;
import io.github.cptfahd.backend.auth.dto.RegisterRequest;
import io.github.cptfahd.backend.auth.dto.UserResponse;
import io.github.cptfahd.backend.common.ApiException;
import io.github.cptfahd.backend.ratelimit.RateLimiter;
import lombok.RequiredArgsConstructor;
import org.springframework.security.authentication.AuthenticationManager;
import org.springframework.security.authentication.UsernamePasswordAuthenticationToken;
import org.springframework.security.core.AuthenticationException;
import org.springframework.security.crypto.password.PasswordEncoder;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.time.Duration;
import java.util.Locale;
import java.util.UUID;

@Service
@RequiredArgsConstructor
public class AuthService {

    /** On top of the per-IP limit: slows guessing one account's password from many addresses. */
    private static final RateLimiter.Limit LOGINS_PER_ACCOUNT = new RateLimiter.Limit("login-email", 20, Duration.ofMinutes(15));

    private final UserRepository userRepository;
    private final PasswordEncoder passwordEncoder;
    private final AuthenticationManager authenticationManager;
    private final SessionService sessions;
    private final RateLimiter rateLimiter;

    @Transactional
    public UserResponse register(RegisterRequest request) {
        // User lowercases these on persist, so compare in lowercase too.
        String username = request.username().trim().toLowerCase(Locale.ROOT);
        String email = request.email().trim().toLowerCase(Locale.ROOT);

        if (userRepository.existsByUsername(username)) {
            throw new DuplicateFieldException("username", "is already taken");
        }
        if (userRepository.existsByEmail(email)) {
            throw new DuplicateFieldException("email", "is already registered");
        }

        String displayName = request.displayName() == null || request.displayName().isBlank()
                ? request.username().trim()
                : request.displayName().trim();

        User user = User.builder()
                .username(username)
                .displayName(displayName)
                .email(email)
                .passwordHash(passwordEncoder.encode(request.password()))
                .build();

        return UserResponse.from(userRepository.saveAndFlush(user));
    }

    /**
     * Verifies email + password through Spring's AuthenticationManager and starts a session for this device.
     *
     * @throws AuthenticationException for an unknown email or a wrong password alike
     *                                 (handled as one 401, so accounts can't be enumerated)
     */
    @Transactional
    public AuthResponse login(LoginRequest request, String ip) {
        rateLimiter.check(LOGINS_PER_ACCOUNT, request.email().trim().toLowerCase(Locale.ROOT));
        var authentication = authenticationManager.authenticate(
                UsernamePasswordAuthenticationToken.unauthenticated(request.email(), request.password()));
        AuthUser user = (AuthUser) authentication.getPrincipal();
        return AuthResponse.of(sessions.start(user.id(), request.deviceName(), ip), user);
    }

    /**
     * Changes the password after checking the current one, and signs out every other device: whoever
     * might have known the old password shouldn't stay signed in with it.
     */
    @Transactional
    public void changePassword(AuthUser principal, ChangePasswordRequest request) {
        User user = userRepository.findById(principal.id()).orElseThrow(() -> ApiException.notFound("user"));
        if (!passwordEncoder.matches(request.currentPassword(), user.getPasswordHash())) {
            throw ApiException.badRequest("currentPassword", "is incorrect");
        }
        user.setPasswordHash(passwordEncoder.encode(request.newPassword()));
        sessions.revokeAllExcept(user.getId(), principal.sessionId());
    }

    /** Sets a new password and signs out every device, e.g. after a password reset. */
    @Transactional
    public void setPassword(UUID userId, String newPassword) {
        User user = userRepository.findById(userId).orElseThrow(() -> ApiException.notFound("user"));
        user.setPasswordHash(passwordEncoder.encode(newPassword));
        sessions.revokeAllExcept(userId, null);
    }
}
