package io.github.cptfahd.backend.realtime;

import org.springframework.beans.factory.annotation.Qualifier;
import org.springframework.context.annotation.Lazy;
import org.springframework.messaging.Message;
import org.springframework.messaging.MessageChannel;
import org.springframework.messaging.MessageHandler;
import org.springframework.messaging.simp.broker.SimpleBrokerMessageHandler;
import org.springframework.messaging.simp.stomp.StompCommand;
import org.springframework.messaging.simp.stomp.StompHeaderAccessor;
import org.springframework.messaging.support.ExecutorChannelInterceptor;
import org.springframework.messaging.support.MessageBuilder;
import org.springframework.stereotype.Component;

/**
 * Answers a SUBSCRIBE that asks for a receipt once the broker has registered it. Spring's simple broker
 * doesn't send receipts itself; with this, a client knows it will hear every event published after the
 * RECEIPT arrives. A subscription the {@link StompAuthInterceptor} refuses never gets one.
 */
@Component
public class SubscribeReceipts implements ExecutorChannelInterceptor {

    private final MessageChannel clientOutbound;

    public SubscribeReceipts(@Lazy @Qualifier("clientOutboundChannel") MessageChannel clientOutbound) {
        this.clientOutbound = clientOutbound;
    }

    @Override
    public void afterMessageHandled(Message<?> message, MessageChannel channel, MessageHandler handler, Exception ex) {
        if (ex != null || !(handler instanceof SimpleBrokerMessageHandler)) return;
        StompHeaderAccessor in = StompHeaderAccessor.wrap(message);
        if (in.getCommand() != StompCommand.SUBSCRIBE || in.getReceipt() == null) return;

        StompHeaderAccessor out = StompHeaderAccessor.create(StompCommand.RECEIPT);
        out.setReceiptId(in.getReceipt());
        out.setSessionId(in.getSessionId());
        clientOutbound.send(MessageBuilder.createMessage(new byte[0], out.getMessageHeaders()));
    }
}
