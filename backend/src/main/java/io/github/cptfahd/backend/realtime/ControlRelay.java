package io.github.cptfahd.backend.realtime;

import io.github.cptfahd.backend.auth.SessionsRevokedEvent;
import io.github.cptfahd.backend.servers.MemberLeftEvent;
import lombok.RequiredArgsConstructor;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.data.redis.connection.Message;
import org.springframework.data.redis.connection.MessageListener;
import org.springframework.data.redis.core.StringRedisTemplate;
import org.springframework.stereotype.Component;
import org.springframework.transaction.event.TransactionalEventListener;
import tools.jackson.databind.JsonNode;
import tools.jackson.databind.json.JsonMapper;

import java.util.ArrayList;
import java.util.List;
import java.util.Map;
import java.util.UUID;

/**
 * Commands about connections, sent to every backend instance through Redis (a user's sockets may be on
 * any of them): close revoked devices' connections, and end a removed member's subscriptions.
 */
@Component
@RequiredArgsConstructor
public class ControlRelay implements MessageListener {

    static final String REDIS_CHANNEL = "doriuss:control";
    private static final Logger log = LoggerFactory.getLogger(ControlRelay.class);

    private final StringRedisTemplate redis;
    private final JsonMapper json;
    private final LiveSessions live;

    @TransactionalEventListener
    public void on(SessionsRevokedEvent event) {
        publish(Map.of("type", "sessions.revoked", "sessionIds", event.sessionIds()));
    }

    @TransactionalEventListener
    public void on(MemberLeftEvent event) {
        publish(Map.of("type", "member.removed", "serverId", event.serverId(), "userId", event.userId()));
    }

    private void publish(Map<String, Object> command) {
        redis.convertAndSend(REDIS_CHANNEL, json.writeValueAsString(command));
    }

    @Override
    public void onMessage(Message message, byte[] pattern) {
        try {
            JsonNode command = json.readTree(message.getBody());
            switch (command.get("type").asString()) {
                case "sessions.revoked" -> {
                    List<UUID> ids = new ArrayList<>();
                    command.get("sessionIds").forEach(id -> ids.add(UUID.fromString(id.asString())));
                    live.closeSessions(ids);
                }
                case "member.removed" -> live.dropSubscriptions(
                        UUID.fromString(command.get("userId").asString()),
                        UUID.fromString(command.get("serverId").asString()));
                default -> log.debug("Ignoring unknown control command {}", command.get("type"));
            }
        } catch (RuntimeException e) {
            log.warn("Dropped a control command that could not be handled", e);
        }
    }
}
