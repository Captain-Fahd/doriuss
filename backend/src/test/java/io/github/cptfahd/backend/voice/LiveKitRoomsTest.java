package io.github.cptfahd.backend.voice;

import com.sun.net.httpserver.HttpServer;
import io.jsonwebtoken.Claims;
import io.jsonwebtoken.Jwts;
import io.jsonwebtoken.security.Keys;
import org.junit.jupiter.api.AfterEach;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;

import java.net.InetSocketAddress;
import java.nio.charset.StandardCharsets;
import java.time.Duration;
import java.util.List;
import java.util.Map;
import java.util.concurrent.CopyOnWriteArrayList;

import static org.assertj.core.api.Assertions.assertThat;

/** The LiveKit server API calls, against a stand-in HTTP server. */
class LiveKitRoomsTest {

    private static final String SECRET = "livekit-test-secret-livekit-test-secret-0123";

    record Request(String path, String authorization, String body) {
    }

    private HttpServer server;
    private final List<Request> requests = new CopyOnWriteArrayList<>();
    private int status = 200;

    @BeforeEach
    void start() throws Exception {
        server = HttpServer.create(new InetSocketAddress("127.0.0.1", 0), 0);
        server.createContext("/", exchange -> {
            requests.add(new Request(exchange.getRequestURI().getPath(),
                    exchange.getRequestHeaders().getFirst("Authorization"),
                    new String(exchange.getRequestBody().readAllBytes(), StandardCharsets.UTF_8)));
            byte[] body = "{}".getBytes();
            exchange.sendResponseHeaders(status, body.length);
            exchange.getResponseBody().write(body);
            exchange.close();
        });
        server.start();
    }

    @AfterEach
    void stop() {
        server.stop(0);
    }

    private LiveKitRooms rooms(String secret) {
        String base = "http://127.0.0.1:" + server.getAddress().getPort();
        var properties = new LiveKitProperties("wss://example.livekit.cloud", "testkey", secret, Duration.ofMinutes(10), base);
        return new LiveKitRooms(properties, new LiveKitTokens(properties));
    }

    @Test
    void removeParticipantCallsTwirpWithARoomAdminToken() {
        rooms(SECRET).removeParticipant("room-1", "user-1");

        Request request = requests.getFirst();
        assertThat(request.path()).isEqualTo("/twirp/livekit.RoomService/RemoveParticipant");
        assertThat(request.body()).contains("\"room\":\"room-1\"").contains("\"identity\":\"user-1\"");
        Claims claims = Jwts.parser()
                .verifyWith(Keys.hmacShaKeyFor(SECRET.getBytes(StandardCharsets.UTF_8)))
                .build()
                .parseSignedClaims(request.authorization().substring("Bearer ".length()))
                .getPayload();
        assertThat(claims.getIssuer()).isEqualTo("testkey");
        assertThat(claims.get("video", Map.class)).containsEntry("room", "room-1").containsEntry("roomAdmin", true);
    }

    @Test
    void deleteRoom() {
        rooms(SECRET).deleteRoom("room-2");
        assertThat(requests.getFirst().path()).isEqualTo("/twirp/livekit.RoomService/DeleteRoom");
        assertThat(requests.getFirst().body()).contains("\"room\":\"room-2\"");
    }

    @Test
    void failuresAreSwallowed() {
        status = 404;
        rooms(SECRET).removeParticipant("room-1", "user-1");
        status = 500;
        rooms(SECRET).deleteRoom("room-1");
        assertThat(requests).hasSize(2);
    }

    @Test
    void doesNothingWhenVoiceIsOff() {
        rooms("").removeParticipant("room-1", "user-1");
        assertThat(requests).isEmpty();
    }

    @Test
    void apiUrlDefaultsToTheClientUrlOverHttp() {
        assertThat(new LiveKitProperties("wss://x.livekit.cloud/", "k", "s", null, null).serverApiUrl())
                .isEqualTo("https://x.livekit.cloud");
        assertThat(new LiveKitProperties("ws://localhost:7880", "k", "s", null, "").serverApiUrl())
                .isEqualTo("http://localhost:7880");
    }
}
