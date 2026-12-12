package io.github.cptfahd.backend.voice;

import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.http.HttpHeaders;
import org.springframework.http.HttpStatusCode;
import org.springframework.http.MediaType;
import org.springframework.http.client.SimpleClientHttpRequestFactory;
import org.springframework.stereotype.Component;
import org.springframework.web.client.RestClient;
import org.springframework.web.client.RestClientException;

import java.time.Duration;
import java.util.Map;

/**
 * The few calls the backend makes to LiveKit's server API (Twirp over HTTP, JSON bodies), so it can end
 * calls it no longer allows: someone removed from (or leaving) a server, a deleted voice channel.
 * Best effort: failures are logged, never thrown, since the membership change has already happened and
 * the call key has been replaced anyway.
 *
 * @see <a href="https://docs.livekit.io/reference/server/server-apis/">LiveKit server APIs</a>
 */
@Component
public class LiveKitRooms {

    private static final Logger log = LoggerFactory.getLogger(LiveKitRooms.class);
    private static final String SERVICE = "/twirp/livekit.RoomService/";

    private final LiveKitProperties properties;
    private final LiveKitTokens tokens;
    private final RestClient http;

    public LiveKitRooms(LiveKitProperties properties, LiveKitTokens tokens) {
        this.properties = properties;
        this.tokens = tokens;
        SimpleClientHttpRequestFactory factory = new SimpleClientHttpRequestFactory();
        factory.setConnectTimeout(Duration.ofSeconds(5));
        factory.setReadTimeout(Duration.ofSeconds(10));
        this.http = RestClient.builder().requestFactory(factory).build();
    }

    /** Disconnects {@code identity} (a user id) from {@code room} (a voice channel id). */
    public void removeParticipant(String room, String identity) {
        call("RemoveParticipant", room, Map.of("room", room, "identity", identity));
    }

    /** Ends the call in {@code room} for everyone. */
    public void deleteRoom(String room) {
        call("DeleteRoom", room, Map.of("room", room));
    }

    private void call(String method, String room, Map<String, String> body) {
        if (!tokens.configured()) return;
        try {
            http.post()
                    .uri(properties.serverApiUrl() + SERVICE + method)
                    .header(HttpHeaders.AUTHORIZATION, "Bearer " + tokens.serverApiToken(room))
                    .contentType(MediaType.APPLICATION_JSON)
                    .body(body)
                    .retrieve()
                    // 404: not in the call, or the room is already gone. That's the outcome we wanted.
                    .onStatus(HttpStatusCode::is4xxClientError, (request, response) -> {
                        if (response.getStatusCode().value() != 404) {
                            log.warn("LiveKit {} for room {} answered {}", method, room, response.getStatusCode());
                        }
                    })
                    .toBodilessEntity();
        } catch (RestClientException e) {
            log.warn("LiveKit {} for room {} failed: {}", method, room, e.getMessage());
        }
    }
}
