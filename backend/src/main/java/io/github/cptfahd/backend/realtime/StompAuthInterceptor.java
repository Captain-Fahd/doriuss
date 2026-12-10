package io.github.cptfahd.backend.realtime;

import io.github.cptfahd.backend.auth.AuthUser;
import io.github.cptfahd.backend.auth.JwtService;
import io.github.cptfahd.backend.auth.UserRepository;
import io.github.cptfahd.backend.channels.ChannelRepository;
import io.github.cptfahd.backend.servers.MembershipRepository;
import io.jsonwebtoken.JwtException;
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
 *   <li>SUBSCRIBE is allowed only to a {@link Topics} destination of a server the user belongs to.</li>
 *   <li>SEND needs an authenticated session.</li>
 * </ul>
 * Throwing here makes Spring answer with a STOMP ERROR frame.
 */
@Component
@RequiredArgsConstructor
public class StompAuthInterceptor implements ChannelInterceptor {

    private static final String BEARER_PREFIX = "Bearer ";

    private final JwtService jwtService;
    private final UserRepository users;
    private final ChannelRepository channels;
    private final MembershipRepository memberships;

    @Override
    public Message<?> preSend(Message<?> message, MessageChannel channel) {
        StompHeaderAccessor accessor = MessageHeaderAccessor.getAccessor(message, StompHeaderAccessor.class);
        if (accessor == null || accessor.getCommand() == null) {
            return message;
        }
        switch (accessor.getCommand()) {
            case CONNECT -> accessor.setUser(authenticate(accessor.getFirstNativeHeader("Authorization")));
            case SUBSCRIBE -> {
                UUID userId = requireUser(accessor.getUser());
                if (!maySubscribe(accessor.getDestination(), userId)) {
                    throw new MessageDeliveryException("cannot subscribe to " + accessor.getDestination());
                }
            }
            case SEND -> requireUser(accessor.getUser());
            default -> {
            }
        }
        return message;
    }

    private Principal authenticate(String header) {
        if (header == null || !header.startsWith(BEARER_PREFIX)) {
            throw new MessageDeliveryException("missing bearer token");
        }
        try {
            UUID userId = jwtService.extractUserId(header.substring(BEARER_PREFIX.length()).trim());
            AuthUser user = users.findById(userId).map(AuthUser::from)
                    .orElseThrow(() -> new MessageDeliveryException("unknown user"));
            return UsernamePasswordAuthenticationToken.authenticated(user, null, user.getAuthorities());
        } catch (JwtException | IllegalArgumentException e) {
            throw new MessageDeliveryException("invalid bearer token");
        }
    }

    private boolean maySubscribe(String destination, UUID userId) {
        Optional<UUID> serverId = Topics.serverId(destination)
                .or(() -> Topics.channelId(destination).flatMap(channels::findServerIdById));
        return serverId.map(id -> memberships.existsByServerIdAndUserId(id, userId)).orElse(false);
    }

    private static UUID requireUser(Principal principal) {
        return StompUsers.id(principal).orElseThrow(() -> new MessageDeliveryException("not authenticated"));
    }
}
