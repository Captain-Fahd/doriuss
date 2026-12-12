package io.github.cptfahd.backend.realtime;

import io.github.cptfahd.backend.auth.AuthUser;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.beans.factory.ObjectProvider;
import org.springframework.messaging.simp.SimpMessageHeaderAccessor;
import org.springframework.messaging.simp.SimpMessageType;
import org.springframework.messaging.simp.broker.SimpleBrokerMessageHandler;
import org.springframework.messaging.support.MessageBuilder;
import org.springframework.stereotype.Component;
import org.springframework.web.socket.CloseStatus;
import org.springframework.web.socket.WebSocketHandler;
import org.springframework.web.socket.WebSocketSession;
import org.springframework.web.socket.handler.WebSocketHandlerDecorator;
import org.springframework.web.socket.handler.WebSocketHandlerDecoratorFactory;

import java.io.IOException;
import java.util.Collection;
import java.util.Map;
import java.util.Set;
import java.util.UUID;
import java.util.concurrent.ConcurrentHashMap;

/**
 * This instance's open WebSocket connections: who each belongs to, which signed-in device (session) it
 * was opened with, and which server each of its subscriptions is about. That lets the backend
 * <ul>
 *   <li>close a device's connections when its session is revoked, and</li>
 *   <li>end a user's subscriptions to a server they left or were removed from, so they stop hearing it.</li>
 * </ul>
 * The STOMP session id is the WebSocket session's id, which ties the two halves together.
 */
@Component
public class LiveSessions implements WebSocketHandlerDecoratorFactory {

    private static final Logger log = LoggerFactory.getLogger(LiveSessions.class);

    /** Closes a revoked device's connection; the client then refreshes, fails, and signs out. */
    static final CloseStatus REVOKED = CloseStatus.POLICY_VIOLATION.withReason("session revoked");

    /** Looked up when needed: the broker is built after the WebSocket config that uses this class. */
    private final ObjectProvider<SimpleBrokerMessageHandler> broker;
    private final Map<String, Connection> connections = new ConcurrentHashMap<>();

    public LiveSessions(ObjectProvider<SimpleBrokerMessageHandler> broker) {
        this.broker = broker;
    }

    private static final class Connection {
        final WebSocketSession socket;
        volatile UUID userId;
        volatile UUID authSessionId;
        /** subscription id → the server it belongs to */
        final Map<String, UUID> subscriptions = new ConcurrentHashMap<>();

        Connection(WebSocketSession socket) {
            this.socket = socket;
        }
    }

    @Override
    public WebSocketHandler decorate(WebSocketHandler handler) {
        return new WebSocketHandlerDecorator(handler) {
            @Override
            public void afterConnectionEstablished(WebSocketSession session) throws Exception {
                connections.put(session.getId(), new Connection(session));
                super.afterConnectionEstablished(session);
            }

            @Override
            public void afterConnectionClosed(WebSocketSession session, CloseStatus status) throws Exception {
                connections.remove(session.getId());
                super.afterConnectionClosed(session, status);
            }
        };
    }

    /** STOMP CONNECT succeeded. */
    void authenticated(String sessionId, AuthUser user) {
        Connection c = connections.get(sessionId);
        if (c == null) return;
        c.userId = user.id();
        c.authSessionId = user.sessionId();
    }

    void subscribed(String sessionId, String subscriptionId, UUID serverId) {
        Connection c = connections.get(sessionId);
        if (c != null && subscriptionId != null) c.subscriptions.put(subscriptionId, serverId);
    }

    void unsubscribed(String sessionId, String subscriptionId) {
        Connection c = connections.get(sessionId);
        if (c != null && subscriptionId != null) c.subscriptions.remove(subscriptionId);
    }

    /** Closes every connection opened with one of these sessions. */
    void closeSessions(Collection<UUID> authSessionIds) {
        Set<UUID> revoked = Set.copyOf(authSessionIds);
        for (Connection c : connections.values()) {
            if (c.authSessionId != null && revoked.contains(c.authSessionId)) {
                try {
                    c.socket.close(REVOKED);
                } catch (IOException e) {
                    log.debug("Closing a revoked connection failed", e);
                }
            }
        }
    }

    /** Ends the user's subscriptions to the server's topic and its channels' topics. */
    void dropSubscriptions(UUID userId, UUID serverId) {
        for (Map.Entry<String, Connection> entry : connections.entrySet()) {
            Connection c = entry.getValue();
            if (!userId.equals(c.userId)) continue;
            c.subscriptions.entrySet().removeIf(sub -> {
                if (!serverId.equals(sub.getValue())) return false;
                SimpMessageHeaderAccessor headers = SimpMessageHeaderAccessor.create(SimpMessageType.UNSUBSCRIBE);
                headers.setSessionId(entry.getKey());
                headers.setSubscriptionId(sub.getKey());
                broker.getObject().getSubscriptionRegistry()
                        .unregisterSubscription(MessageBuilder.createMessage(new byte[0], headers.getMessageHeaders()));
                return true;
            });
        }
    }
}
