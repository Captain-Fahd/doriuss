package io.github.cptfahd.backend.realtime;

import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Configuration;
import org.springframework.data.redis.connection.RedisConnectionFactory;
import org.springframework.data.redis.listener.ChannelTopic;
import org.springframework.data.redis.listener.RedisMessageListenerContainer;
import org.springframework.scheduling.annotation.EnableScheduling;

/** Also turns on scheduling, for the presence heartbeat and sweep. */
@Configuration
@EnableScheduling
public class RedisConfig {

    @Bean
    RedisMessageListenerContainer realtimeListenerContainer(RedisConnectionFactory connectionFactory, RedisRelay relay,
                                                            ControlRelay control) {
        RedisMessageListenerContainer container = new RedisMessageListenerContainer();
        container.setConnectionFactory(connectionFactory);
        container.addMessageListener(relay, ChannelTopic.of(RealtimeBroadcaster.REDIS_CHANNEL));
        container.addMessageListener(control, ChannelTopic.of(ControlRelay.REDIS_CHANNEL));
        return container;
    }
}
