package io.github.cptfahd.backend.realtime;

import lombok.RequiredArgsConstructor;
import org.springframework.data.redis.core.StringRedisTemplate;
import org.springframework.stereotype.Component;
import tools.jackson.databind.json.JsonMapper;

import java.util.LinkedHashMap;
import java.util.Map;

/**
 * The one way features push live events to clients. Events go out on a Redis pub/sub channel and every
 * backend instance's {@link RedisRelay} forwards them to its own subscribers.
 */
@Component
@RequiredArgsConstructor
public class RealtimeBroadcaster {

    static final String REDIS_CHANNEL = "doriuss:realtime";

    private final StringRedisTemplate redis;
    private final JsonMapper json;

    /** Sends {@code {"type": type, "data": data}} to everyone subscribed to {@code destination}. */
    public void send(String destination, String type, Object data) {
        Map<String, Object> event = new LinkedHashMap<>();
        event.put("type", type);
        event.put("data", data);
        Map<String, Object> envelope = Map.of("destination", destination, "event", event);
        redis.convertAndSend(REDIS_CHANNEL, json.writeValueAsString(envelope));
    }
}
