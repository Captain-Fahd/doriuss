package io.github.cptfahd.backend.ratelimit;

import jakarta.servlet.FilterChain;
import jakarta.servlet.ServletException;
import jakarta.servlet.http.HttpServletRequest;
import jakarta.servlet.http.HttpServletResponse;
import org.springframework.http.HttpHeaders;
import org.springframework.http.MediaType;
import org.springframework.web.filter.OncePerRequestFilter;

import java.io.IOException;
import java.time.Duration;
import java.util.List;
import java.util.regex.Pattern;

/**
 * Per-IP limits, checked before authentication. Tight on what attackers would hammer (logging in,
 * registering, password resets, invite codes), loose on everything else. Per-account limits (e.g. on
 * one email address) are in the services.
 * <p>
 * The IP is {@code request.getRemoteAddr()}: behind Caddy that is only the client's when forwarded
 * headers are trusted ({@code server.forward-headers-strategy=native}, as in the prod profile).
 */
public class RateLimitFilter extends OncePerRequestFilter {

    private record Rule(String method, Pattern path, RateLimiter.Limit limit) {
        boolean matches(HttpServletRequest request) {
            return method.equals(request.getMethod()) && path.matcher(request.getRequestURI()).matches();
        }
    }

    private static Rule rule(String method, String path, String bucket, int limit, Duration window) {
        return new Rule(method, Pattern.compile(path), new RateLimiter.Limit(bucket, limit, window));
    }

    private static final List<Rule> RULES = List.of(
            rule("POST", "/api/v1/auth/login", "login", 10, Duration.ofMinutes(1)),
            rule("POST", "/api/v1/auth/register", "register", 5, Duration.ofHours(1)),
            rule("POST", "/api/v1/auth/refresh", "refresh", 30, Duration.ofMinutes(1)),
            rule("POST", "/api/v1/auth/password-reset", "reset", 5, Duration.ofHours(1)),
            rule("POST", "/api/v1/auth/password-reset/confirm", "reset-confirm", 10, Duration.ofHours(1)),
            rule("PUT", "/api/v1/users/me/password", "password", 10, Duration.ofHours(1)),
            rule("POST", "/api/v1/invites/[^/]+", "invite", 20, Duration.ofHours(1)),
            rule("POST", "/api/v1/livekit/webhook", "webhook", 600, Duration.ofMinutes(1)));

    /** Everything else, including the WebSocket handshake: generous, just to blunt floods. */
    private static final RateLimiter.Limit GENERAL = new RateLimiter.Limit("api", 600, Duration.ofMinutes(1));

    private final RateLimiter limiter;

    public RateLimitFilter(RateLimiter limiter) {
        this.limiter = limiter;
    }

    @Override
    protected void doFilterInternal(HttpServletRequest request, HttpServletResponse response, FilterChain chain)
            throws ServletException, IOException {
        String ip = request.getRemoteAddr();
        try {
            for (Rule rule : RULES) {
                if (rule.matches(request)) limiter.check(rule.limit(), ip);
            }
            limiter.check(GENERAL, ip);
        } catch (RateLimitedException e) {
            response.setStatus(429);
            response.setHeader(HttpHeaders.RETRY_AFTER, Long.toString(e.getRetryAfterSeconds()));
            response.setContentType(MediaType.APPLICATION_JSON_VALUE);
            response.getWriter().write("{\"errors\":{\"rate\":\"" + e.getMessage() + "\"}}");
            return;
        }
        chain.doFilter(request, response);
    }
}
