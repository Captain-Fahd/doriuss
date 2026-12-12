package io.github.cptfahd.backend.ratelimit;

import io.github.cptfahd.backend.auth.RefreshTokens;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.data.redis.core.StringRedisTemplate;
import org.springframework.stereotype.Component;

import java.time.Clock;
import java.time.Duration;

/**
 * Fixed-window counters in Redis, shared by every backend instance: at most {@code limit} hits per
 * {@code window} for one key. Redis being down lets requests through (logged) rather than taking the
 * whole API down with it.
 */
@Component
public class RateLimiter {

    private static final Logger log = LoggerFactory.getLogger(RateLimiter.class);

    private final StringRedisTemplate redis;
    private final Clock clock;
    private final boolean enabled;

    public RateLimiter(StringRedisTemplate redis, Clock clock,
                       @Value("${app.rate-limit.enabled:true}") boolean enabled) {
        this.redis = redis;
        this.clock = clock;
        this.enabled = enabled;
    }

    /** One limit: {@code limit} hits per {@code window}, counted separately per bucket. */
    public record Limit(String bucket, int limit, Duration window) {
    }

    /**
     * Counts a hit for {@code key} (an IP address, a user id...).
     *
     * @throws RateLimitedException if this hit is over the limit
     */
    public void check(Limit limit, String key) {
        if (!enabled) return;
        long windowSeconds = limit.window().toSeconds();
        long now = clock.instant().getEpochSecond();
        long windowIndex = now / windowSeconds;
        // Keys are hashed, so Redis never holds plain email addresses.
        String redisKey = "rl:" + limit.bucket() + ":" + RefreshTokens.hash(key).substring(0, 32) + ":" + windowIndex;
        Long count;
        try {
            count = redis.opsForValue().increment(redisKey);
            if (count != null && count == 1) redis.expire(redisKey, limit.window().plusSeconds(1));
        } catch (RuntimeException e) {
            log.warn("Rate limiting skipped: Redis unavailable ({})", e.getMessage());
            return;
        }
        if (count != null && count > limit.limit()) {
            throw new RateLimitedException(Math.max(1, (windowIndex + 1) * windowSeconds - now));
        }
    }
}
