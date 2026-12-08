package io.github.cptfahd.backend.realtime;

import lombok.RequiredArgsConstructor;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.data.redis.connection.Message;
import org.springframework.data.redis.connection.MessageListener;
import org.springframework.messaging.simp.SimpMessageHeaderAccessor;
import org.springframework.messaging.simp.SimpMessageType;
import org.springframework.messaging.simp.SimpMessagingTemplate;
import org.springframework.messaging.support.MessageBuilder;
import org.springframework.stereotype.Component;
import org.springframework.util.MimeTypeUtils;
import tools.jackson.databind.JsonNode;
import tools.jackson.databind.json.JsonMapper;

/** Forwards events from the Redis channel to this instance's STOMP subscribers. */
@Component
@RequiredArgsConstructor
public class RedisRelay implements MessageListener {

    private static final Logger log = LoggerFactory.getLogger(RedisRelay.class);

    private final SimpMessagingTemplate stomp;
    private final JsonMapper json;

    @Override
    public void onMessage(Message message, byte[] pattern) {
        try {
            JsonNode envelope = json.readTree(message.getBody());
            String destination = envelope.get("destination").asString();
            byte[] body = json.writeValueAsBytes(envelope.get("event"));

            // Send the bytes as-is, labelled JSON, rather than letting a converter re-encode them.
            SimpMessageHeaderAccessor headers = SimpMessageHeaderAccessor.create(SimpMessageType.MESSAGE);
            headers.setContentType(MimeTypeUtils.APPLICATION_JSON);
            headers.setLeaveMutable(true);
            stomp.send(destination, MessageBuilder.createMessage(body, headers.getMessageHeaders()));
        } catch (RuntimeException e) {
            log.warn("Dropped a realtime event that could not be relayed", e);
        }
    }
}
