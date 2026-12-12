package io.github.cptfahd.backend.support;

import org.junit.jupiter.api.AfterEach;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.boot.test.web.server.LocalServerPort;
import org.springframework.messaging.simp.stomp.*;
import org.springframework.scheduling.concurrent.ThreadPoolTaskScheduler;
import org.springframework.web.socket.WebSocketHttpHeaders;
import org.springframework.web.socket.client.standard.StandardWebSocketClient;
import org.springframework.web.socket.messaging.WebSocketStompClient;

import java.lang.reflect.Type;
import java.nio.charset.StandardCharsets;
import java.util.ArrayList;
import java.util.List;
import java.util.concurrent.*;

import static org.assertj.core.api.Assertions.assertThat;

/** API tests with a real HTTP port, so STOMP clients can connect to {@code /ws}. */
@SpringBootTest(webEnvironment = SpringBootTest.WebEnvironment.RANDOM_PORT)
public abstract class RealtimeIntegrationTest extends ApiIntegrationTest {

    @LocalServerPort
    protected int port;

    private final List<StompSession> sessions = new ArrayList<>();

    @AfterEach
    void disconnectAll() {
        sessions.forEach(s -> {
            if (s.isConnected()) s.disconnect();
        });
        sessions.clear();
    }

    /** Connects with the token (or none) and waits for CONNECTED. */
    protected StompSession connect(String token) throws Exception {
        WebSocketStompClient client = new WebSocketStompClient(new StandardWebSocketClient());
        ThreadPoolTaskScheduler scheduler = new ThreadPoolTaskScheduler();
        scheduler.initialize();
        client.setTaskScheduler(scheduler); // needed for receipts
        StompHeaders headers = new StompHeaders();
        if (token != null) headers.add("Authorization", "Bearer " + token);
        StompSession session = client.connectAsync("ws://localhost:" + port + "/ws", new WebSocketHttpHeaders(),
                headers, new StompSessionHandlerAdapter() {
                }).get(5, TimeUnit.SECONDS);
        sessions.add(session);
        return session;
    }

    /**
     * Subscribes and waits until the broker has registered it, by asking for a receipt.
     * Events arrive as raw JSON strings.
     */
    protected Inbox subscribe(StompSession session, String destination) throws Exception {
        Inbox inbox = new Inbox();
        session.setAutoReceipt(true);
        CountDownLatch registered = new CountDownLatch(1);
        StompSession.Subscription subscription = session.subscribe(destination, inbox);
        subscription.addReceiptTask(registered::countDown);
        assertThat(registered.await(5, TimeUnit.SECONDS)).as("subscription receipt for " + destination).isTrue();
        return inbox;
    }

    /** Collects the events on one subscription. */
    public static class Inbox implements StompFrameHandler {
        private final BlockingQueue<String> events = new LinkedBlockingQueue<>();

        @Override
        public Type getPayloadType(StompHeaders headers) {
            return byte[].class;
        }

        @Override
        public void handleFrame(StompHeaders headers, Object payload) {
            events.add(new String((byte[]) payload, StandardCharsets.UTF_8));
        }

        /** The next event, failing the test if none arrives within 5 seconds. */
        public String next() throws InterruptedException {
            String event = events.poll(5, TimeUnit.SECONDS);
            assertThat(event).as("an event within 5s").isNotNull();
            return event;
        }

        /** The next event of the given type, skipping others. */
        public String next(String type) throws InterruptedException {
            while (true) {
                String event = next();
                if (read(event, "$.type").equals(type)) return event;
            }
        }

        /** Forgets whatever has arrived so far. */
        public void clear() {
            events.clear();
        }

        /** Asserts nothing arrives for a short while. */
        public void expectNothing() throws InterruptedException {
            assertThat(events.poll(500, TimeUnit.MILLISECONDS)).isNull();
        }
    }
}
