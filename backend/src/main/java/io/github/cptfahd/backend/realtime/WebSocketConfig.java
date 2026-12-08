package io.github.cptfahd.backend.realtime;

import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.beans.factory.annotation.Qualifier;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.context.annotation.Configuration;
import org.springframework.context.annotation.Lazy;
import org.springframework.messaging.simp.config.ChannelRegistration;
import org.springframework.messaging.simp.config.MessageBrokerRegistry;
import org.springframework.scheduling.TaskScheduler;
import org.springframework.web.socket.config.annotation.EnableWebSocketMessageBroker;
import org.springframework.web.socket.config.annotation.StompEndpointRegistry;
import org.springframework.web.socket.config.annotation.WebSocketMessageBrokerConfigurer;

import java.util.List;

/**
 * STOMP over a plain WebSocket at {@code /ws}. Clients subscribe to {@code /topic/...} (see {@link Topics})
 * and send to {@code /app/...}.
 * <p>
 * The broker is Spring's in-memory one. Events reach it through Redis ({@link RealtimeBroadcaster} →
 * {@link RedisRelay}), so with several backend instances each one delivers every event to its own sockets.
 */
@Configuration
@EnableWebSocketMessageBroker
public class WebSocketConfig implements WebSocketMessageBrokerConfigurer {

    /** Server and client heartbeats, so dead connections are noticed and presence goes offline. */
    private static final long HEARTBEAT_MS = 10_000;

    private final StompAuthInterceptor authInterceptor;
    private final SubscribeReceipts subscribeReceipts;
    private final List<String> allowedOrigins;
    private TaskScheduler brokerScheduler;

    public WebSocketConfig(StompAuthInterceptor authInterceptor, SubscribeReceipts subscribeReceipts,
                           @Value("${app.cors.allowed-origins:http://localhost:3000}") List<String> allowedOrigins) {
        this.authInterceptor = authInterceptor;
        this.subscribeReceipts = subscribeReceipts;
        this.allowedOrigins = allowedOrigins;
    }

    @Autowired
    void setBrokerScheduler(@Lazy @Qualifier("messageBrokerTaskScheduler") TaskScheduler scheduler) {
        this.brokerScheduler = scheduler;
    }

    @Override
    public void registerStompEndpoints(StompEndpointRegistry registry) {
        // Desktop and mobile clients send no Origin header and are always allowed; browsers must be listed.
        registry.addEndpoint("/ws").setAllowedOrigins(allowedOrigins.toArray(String[]::new));
    }

    @Override
    public void configureMessageBroker(MessageBrokerRegistry registry) {
        registry.enableSimpleBroker("/topic")
                .setHeartbeatValue(new long[]{HEARTBEAT_MS, HEARTBEAT_MS})
                .setTaskScheduler(brokerScheduler);
        registry.setApplicationDestinationPrefixes("/app");
    }

    @Override
    public void configureClientInboundChannel(ChannelRegistration registration) {
        registration.interceptors(authInterceptor, subscribeReceipts);
    }
}
