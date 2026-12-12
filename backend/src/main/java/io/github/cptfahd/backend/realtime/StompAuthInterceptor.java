package io.github.cptfahd.backend.realtime;

import io.github.cptfahd.backend.auth.AccessTokenAuthenticator;
import io.github.cptfahd.backend.auth.AuthUser;
import io.github.cptfahd.backend.channels.ChannelRepository;
import io.github.cptfahd.backend.servers.MembershipRepository;
import lombok.RequiredArgsConstructor;
import org.springframework.messaging.Message;
import org.springframework.messaging.MessageChannel;
import org.springframework.messaging.MessageDeliveryException;
import org.springframework.messaging.simp.stomp.StompCommand;
import org.springframework.messaging.simp.stomp.StompHeaderAccessor;
import org.springframework.messaging.support.ChannelInterceptor;
import org.springframework.messaging.support.MessageHeaderAccessor;
import org.springframework.security.authentication.UsernamePasswordAuthenticationToken;
import org.springframework.stereotype.Component;

import java.security.Principal;
import java.util.Optional;
import java.util.UUID;

/**
 * Authenticates the STOMP session and guards subscriptions.
 * <ul>
 *   <li>CONNECT must carry {@code Authorization: Bearer <jwt>} as a STOMP header. Browsers can't set
 *       headers on the WebSocket handshake, so the token travels in the first frame instead.</li>
 *   <li>SUBSCRIBE is allowed only to a {@link Topics} destination of a server the user belongs to, or to
 *       the user's own topic. {@link LiveSessions} remembers which server each subscription is about.</li>
 *   <li>SEND needs an authenticated session.</li>
 * </ul>
 * Throwing here makes Spring answer with a STOMP ERROR frame.
 */
@Component
@RequiredArgsConstructor
public class StompAuthInterceptor implements ChannelInterceptor {

    private static final String BEARER_PREFIX = "Bearer ";

    private final AccessTokenAuthenticator authenticator;
    private final ChannelRepository channels;
    private final MembershipRepository memberships;
    private final LiveSessions live;

    @Override
    public Message<?> preSend(Message<?> message, MessageChannel channel) {
        StompHeaderAccessor accessor = MessageHeaderAccessor.getAccessor(message, StompHeaderAccessor.class);
        if (accessor == null || accessor.getCommand() == null) {
            return message;
        }
        switch (accessor.getCommand()) {
            case CONNECT -> {
                var principal = authenticate(accessor.getFirstNativeHeader("Authorization"));
                accessor.setUser(principal);
                StompUsers.user(principal).ifPresent(user -> live.authenticated(accessor.getSessionId(), user));
            }
            case SUBSCRIBE -> {
                UUID userId = requireUser(accessor.getUser());
                String destination = accessor.getDestination();
                if (Topics.userId(destination).filter(userId::equals).isPresent()) return message;
                UUID serverId = serverOf(destination)
                        .filter(id -> memberships.existsByServerIdAndUserId(id, userId))
                        .orElseThrow(() -> new MessageDeliveryException("cannot subscribe to " + destination));
                live.subscribed(accessor.getSessionId(), accessor.getSubscriptionId(), serverId);
            }
            case UNSUBSCRIBE -> live.unsubscribed(accessor.getSessionId(), accessor.getSubscriptionId());
            case SEND -> requireUser(accessor.getUser());
            default -> {
            }
        }
        return message;
    }

    private UsernamePasswordAuthenticationToken authenticate(String header) {
        if (header == null || !header.startsWith(BEARER_PREFIX)) {
            throw new MessageDeliveryException("missing bearer token");
        }
        AuthUser user = authenticator.authenticate(header.substring(BEARER_PREFIX.length()).trim())
                .orElseThrow(() -> new MessageDeliveryException("invalid bearer token"));
        return UsernamePasswordAuthenticationToken.authenticated(user, null, user.getAuthorities());
    }

    /** The server a server or channel topic belongs to. */
    private Optional<UUID> serverOf(String destination) {
        return Topics.serverId(destination)
                .or(() -> Topics.channelId(destination).flatMap(channels::findServerIdById));
    }

    private static UUID requireUser(Principal principal) {
        return StompUsers.id(principal).orElseThrow(() -> new MessageDeliveryException("not authenticated"));
    }
}
