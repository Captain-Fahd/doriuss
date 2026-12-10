package io.github.cptfahd.backend.voice;

import lombok.RequiredArgsConstructor;
import org.springframework.data.redis.core.StringRedisTemplate;
import org.springframework.data.redis.core.script.RedisScript;
import org.springframework.stereotype.Component;

import java.util.ArrayList;
import java.util.Collections;
import java.util.List;
import java.util.UUID;

/**
 * Who is in each voice channel, as LiveKit last told us, kept in Redis so every instance agrees.
 * <p>
 * One hash per channel: user id → LiveKit participant sid. Keeping the sid matters when someone joins
 * again from another device: LiveKit replaces the old participant, and the old one's "left" webhook
 * must not remove the new one.
 */
@Component
@RequiredArgsConstructor
public class VoiceRoster {

    /** Deletes the field only if it still holds the sid that left. */
    private static final RedisScript<Long> LEAVE = RedisScript.of("""
            if redis.call('HGET', KEYS[1], ARGV[1]) == ARGV[2] then
              return redis.call('HDEL', KEYS[1], ARGV[1])
            end
            return 0
            """, Long.class);

    private final StringRedisTemplate redis;

    /** @return true if this changed who is in the channel */
    public boolean joined(UUID channelId, UUID userId, String sid) {
        Boolean added = redis.<String, String>opsForHash().putIfAbsent(key(channelId), userId.toString(), sid);
        if (Boolean.TRUE.equals(added)) return true;
        redis.opsForHash().put(key(channelId), userId.toString(), sid);
        return false;
    }

    /** @return true if this changed who is in the channel */
    public boolean left(UUID channelId, UUID userId, String sid) {
        Long removed = redis.execute(LEAVE, List.of(key(channelId)), userId.toString(), sid);
        return removed != null && removed > 0;
    }

    /** @return true if anyone was in the channel */
    public boolean clear(UUID channelId) {
        return Boolean.TRUE.equals(redis.delete(key(channelId)));
    }

    /** User ids in the channel, in no particular order. */
    public List<UUID> participants(UUID channelId) {
        var ids = redis.<String, String>opsForHash().keys(key(channelId));
        if (ids.isEmpty()) return Collections.emptyList();
        List<UUID> result = new ArrayList<>(ids.size());
        for (String id : ids) result.add(UUID.fromString(id));
        Collections.sort(result);
        return result;
    }

    private static String key(UUID channelId) {
        return "voice:" + channelId;
    }
}
