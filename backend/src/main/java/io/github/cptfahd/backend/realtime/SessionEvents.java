package io.github.cptfahd.backend.realtime;

import lombok.RequiredArgsConstructor;
import org.springframework.context.event.EventListener;
import org.springframework.messaging.simp.SimpMessageHeaderAccessor;
import org.springframework.stereotype.Component;
import org.springframework.web.socket.messaging.SessionConnectedEvent;
import org.springframework.web.socket.messaging.SessionDisconnectEvent;

/** STOMP session lifecycle → presence. A disconnect may be reported twice; presence handles that. */
@Component
@RequiredArgsConstructor
public class SessionEvents {

    private final PresenceService presence;

    @EventListener
    public void onConnected(SessionConnectedEvent event) {
        String sessionId = SimpMessageHeaderAccessor.getSessionId(event.getMessage().getHeaders());
        StompUsers.id(event.getUser()).ifPresent(userId -> presence.connected(userId, sessionId));
    }

    @EventListener
    public void onDisconnected(SessionDisconnectEvent event) {
        StompUsers.id(event.getUser()).ifPresent(userId -> presence.disconnected(userId, event.getSessionId()));
    }
}
