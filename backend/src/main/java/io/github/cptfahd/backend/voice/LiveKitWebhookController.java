package io.github.cptfahd.backend.voice;

import lombok.RequiredArgsConstructor;
import org.springframework.http.HttpHeaders;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestHeader;
import org.springframework.web.bind.annotation.RestController;
import tools.jackson.databind.JsonNode;
import tools.jackson.databind.json.JsonMapper;

/**
 * Receives LiveKit's webhooks. It is public (LiveKit has no user token); the signature check in
 * {@link LiveKitTokens#verifyWebhook} is what keeps anyone else from faking joins and leaves.
 */
@RestController
@RequiredArgsConstructor
public class LiveKitWebhookController {

    public static final String PATH = "/api/v1/livekit/webhook";

    private final LiveKitTokens tokens;
    private final VoiceService voice;
    private final JsonMapper json;

    // LiveKit sends Content-Type application/webhook+json, so take the body as text and parse it ourselves.
    @PostMapping(path = PATH, consumes = "*/*")
    public ResponseEntity<Void> receive(@RequestHeader(name = HttpHeaders.AUTHORIZATION, required = false) String authorization,
                                        @RequestBody String body) {
        tokens.verifyWebhook(authorization, body);
        JsonNode event = json.readTree(body);
        String room = event.path("room").path("name").asString(null);
        JsonNode participant = event.path("participant");
        String identity = participant.path("identity").asString(null);
        String sid = participant.path("sid").asString("");
        switch (event.path("event").asString("")) {
            case "participant_joined" -> voice.participantJoined(room, identity, sid);
            case "participant_left" -> voice.participantLeft(room, identity, sid);
            case "room_finished" -> voice.roomFinished(room);
            default -> {
                // room_started, track_published and the rest don't change who is in a channel
            }
        }
        return ResponseEntity.ok().build();
    }
}
