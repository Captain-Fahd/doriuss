package io.github.cptfahd.backend.auth;

import io.github.cptfahd.backend.common.ApiException;
import io.github.cptfahd.backend.ratelimit.RateLimiter;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.context.ApplicationEventPublisher;
import org.springframework.http.HttpStatus;
import org.springframework.scheduling.annotation.Async;
import org.springframework.scheduling.annotation.Scheduled;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.transaction.event.TransactionalEventListener;

import java.security.SecureRandom;
import java.time.Clock;
import java.time.Duration;
import java.time.OffsetDateTime;
import java.util.Locale;

/**
 * "Forgot password": a one-time code by email, then a new password with that code.
 * <ul>
 *   <li>Asking always gets the same answer, so it can't be used to find out which addresses have accounts.</li>
 *   <li>Codes are 12 characters from a 32-letter alphabet (60 bits), last 30 minutes, work once, and are
 *       limited per IP and per address; only their hash is stored.</li>
 *   <li>A successful reset signs out every device.</li>
 * </ul>
 */
@Service
public class PasswordResetService {

    private static final Logger log = LoggerFactory.getLogger(PasswordResetService.class);

    /** No 0/O or 1/I, and case doesn't matter, so codes survive being read aloud or retyped. */
    private static final String ALPHABET = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789";
    private static final int CODE_LENGTH = 12;
    static final Duration VALID_FOR = Duration.ofMinutes(30);
    private static final RateLimiter.Limit PER_ADDRESS = new RateLimiter.Limit("reset-email", 3, Duration.ofHours(1));
    private static final SecureRandom RANDOM = new SecureRandom();

    private final UserRepository users;
    private final PasswordResetRepository resets;
    private final AuthService authService;
    private final PasswordResetMailer mailer;
    private final RateLimiter rateLimiter;
    private final ApplicationEventPublisher events;
    private final Clock clock;
    private final boolean mailConfigured;

    public PasswordResetService(UserRepository users, PasswordResetRepository resets, AuthService authService,
                                PasswordResetMailer mailer, RateLimiter rateLimiter,
                                ApplicationEventPublisher events, Clock clock,
                                @Value("${spring.mail.host:}") String mailHost) {
        this.users = users;
        this.resets = resets;
        this.authService = authService;
        this.mailer = mailer;
        this.rateLimiter = rateLimiter;
        this.events = events;
        this.clock = clock;
        this.mailConfigured = !mailHost.isBlank();
    }

    /** Emails a code if the address has an account. The reply is the same either way. */
    @Transactional
    public void request(String email) {
        if (!mailConfigured) {
            throw new ApiException(HttpStatus.SERVICE_UNAVAILABLE, "email", "isn't set up on this server");
        }
        String normalized = email.trim().toLowerCase(Locale.ROOT);
        rateLimiter.check(PER_ADDRESS, normalized);
        users.findByEmail(normalized).ifPresent(user -> {
            resets.deleteByUserId(user.getId()); // only the newest code works
            String code = newCode();
            OffsetDateTime now = OffsetDateTime.now(clock);
            resets.save(PasswordReset.builder()
                    .user(user)
                    .codeHash(RefreshTokens.hash(normalize(code)))
                    .createdAt(now)
                    .expiresAt(now.plus(VALID_FOR))
                    .build());
            events.publishEvent(new PasswordResetRequestedEvent(user.getEmail(), user.getDisplayName(), code));
        });
    }

    /**
     * Sets the new password if the code is good, and signs out every device.
     *
     * @throws ApiException 400 {@code {"code": ...}} if the code is wrong, used or expired
     */
    @Transactional
    public void confirm(String code, String newPassword) {
        OffsetDateTime now = OffsetDateTime.now(clock);
        PasswordReset reset = resets.findByCodeHash(RefreshTokens.hash(normalize(code)))
                .filter(r -> r.getUsedAt() == null && r.getExpiresAt().isAfter(now))
                .orElseThrow(() -> ApiException.badRequest("code", "is wrong or has expired"));
        reset.setUsedAt(now);
        authService.setPassword(reset.getUser().getId(), newPassword);
    }

    @Async
    @TransactionalEventListener
    public void onRequested(PasswordResetRequestedEvent event) {
        try {
            mailer.send(event.email(), event.displayName(), event.code(), VALID_FOR);
        } catch (RuntimeException e) {
            log.warn("Could not send a password reset email: {}", e.getMessage());
        }
    }

    @Scheduled(cron = "0 23 4 * * *")
    @Transactional
    public void purge() {
        resets.deleteExpiredBefore(OffsetDateTime.now(clock).minus(Duration.ofDays(1)));
    }

    /** e.g. "K7QM-2XWD-H9TA". */
    private static String newCode() {
        StringBuilder code = new StringBuilder();
        for (int i = 0; i < CODE_LENGTH; i++) {
            if (i > 0 && i % 4 == 0) code.append('-');
            code.append(ALPHABET.charAt(RANDOM.nextInt(ALPHABET.length())));
        }
        return code.toString();
    }

    /** Ignores case, spaces and dashes, so "k7qm 2xwd h9ta" is the same code. */
    static String normalize(String code) {
        return code == null ? "" : code.replaceAll("[\\s-]", "").toUpperCase(Locale.ROOT);
    }
}
