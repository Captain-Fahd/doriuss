package io.github.cptfahd.backend.voice;

import io.github.cptfahd.backend.realtime.Topics;
import io.github.cptfahd.backend.support.RealtimeIntegrationTest;
import io.jsonwebtoken.Claims;
import io.jsonwebtoken.Jwts;
import io.jsonwebtoken.security.Keys;
import org.junit.jupiter.api.Test;
import org.springframework.http.HttpHeaders;

import javax.crypto.SecretKey;
import java.nio.charset.StandardCharsets;
import java.time.Instant;
import java.util.Date;
import java.util.List;
import java.util.Map;
import java.util.UUID;

import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

class VoiceTest extends RealtimeIntegrationTest {

    // Matches src/test/resources/application.properties.
    private static final String KEY = "testkey";
    private static final SecretKey SECRET =
            Keys.hmacShaKeyFor("livekit-test-secret-livekit-test-secret-0123".getBytes(StandardCharsets.UTF_8));

    @Test
    void membersGetAJoinTokenScopedToTheChannel() throws Exception {
        String alice = tokenFor("alice");
        String server = read(createServer(alice, "Club"), "$.id");
        String voice = voiceChannelId(alice, server);

        String body = call("POST", alice, "/api/v1/channels/" + voice + "/voice", null)
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.url").value("ws://livekit.test:7880"))
                .andExpect(jsonPath("$.room").value(voice))
                .andReturn().getResponse().getContentAsString();

        Claims claims = Jwts.parser().verifyWith(SECRET).build().parseSignedClaims(read(body, "$.token")).getPayload();
        assertThat(claims.getIssuer()).isEqualTo(KEY);
        assertThat(claims.getSubject()).isEqualTo(userId(alice).toString());
        assertThat(claims.get("name")).isEqualTo("ALICE");
        assertThat(claims.getExpiration()).isBefore(Date.from(Instant.now().plusSeconds(11 * 60)));
        @SuppressWarnings("unchecked")
        Map<String, Object> grant = (Map<String, Object>) claims.get("video");
        assertThat(grant).containsEntry("room", voice).containsEntry("roomJoin", true)
                .containsEntry("canPublishSources", List.of("microphone", "camera", "screen_share", "screen_share_audio"))
                .containsEntry("canPublishData", false);
    }

    @Test
    void membersShareOneCallKeyThatIsReplacedWhenSomeoneLeaves() throws Exception {
        String alice = tokenFor("alice");
        String bob = tokenFor("bob");
        String carol = tokenFor("carol");
        String serverJson = createServer(alice, "Club");
        String server = read(serverJson, "$.id");
        join(bob, serverJson);
        join(carol, serverJson);
        String voice = voiceChannelId(alice, server);
        Inbox aliceInbox = subscribe(connect(alice), Topics.server(UUID.fromString(server)));

        String joined = call("POST", alice, "/api/v1/channels/" + voice + "/voice", null)
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.e2ee.keyIndex").value(0))
                .andReturn().getResponse().getContentAsString();
        String key = read(joined, "$.e2ee.key");
        assertThat(java.util.Base64.getUrlDecoder().decode(key)).hasSize(32);
        call("GET", bob, "/api/v1/servers/" + server + "/voice/key", null)
                .andExpect(jsonPath("$.key").value(key))
                .andExpect(jsonPath("$.keyIndex").value(0));

        call("DELETE", carol, "/api/v1/servers/" + server + "/members/me", null).andExpect(status().isNoContent());
        String rotated = aliceInbox.next("voice.key.rotated");
        assertThat(rotated).doesNotContain(key);
        aliceInbox.next("members.changed");

        String fresh = call("GET", alice, "/api/v1/servers/" + server + "/voice/key", null)
                .andExpect(jsonPath("$.keyIndex").value(1))
                .andReturn().getResponse().getContentAsString();
        assertThat(read(fresh, "$.key")).isNotEqualTo(key);
        assertThat(rotated).doesNotContain(read(fresh, "$.key"));
        call("GET", carol, "/api/v1/servers/" + server + "/voice/key", null).andExpect(status().isNotFound());
        call("POST", carol, "/api/v1/channels/" + voice + "/voice", null).andExpect(status().isNotFound());
    }

    @Test
    void textChannelsAndOutsidersGetNoToken() throws Exception {
        String alice = tokenFor("alice");
        String bob = tokenFor("bob");
        String server = read(createServer(alice, "Club"), "$.id");

        call("POST", alice, "/api/v1/channels/" + generalChannelId(alice, server) + "/voice", null)
                .andExpect(status().isBadRequest())
                .andExpect(jsonPath("$.errors.channel").exists());
        call("POST", bob, "/api/v1/channels/" + voiceChannelId(alice, server) + "/voice", null)
                .andExpect(status().isNotFound());
        call("GET", bob, "/api/v1/servers/" + server + "/voice", null).andExpect(status().isNotFound());
        call("POST", null, "/api/v1/channels/" + voiceChannelId(alice, server) + "/voice", null)
                .andExpect(status().isUnauthorized());
    }

    @Test
    void webhooksTrackWhoIsInVoiceAndTellTheServer() throws Exception {
        String alice = tokenFor("alice");
        String bob = tokenFor("bob");
        String serverJson = createServer(alice, "Club");
        String server = read(serverJson, "$.id");
        join(bob, serverJson);
        String voice = voiceChannelId(alice, server);
        String aliceId = userId(alice).toString();
        Inbox bobInbox = subscribe(connect(bob), Topics.server(UUID.fromString(server)));

        webhook(participantEvent("participant_joined", voice, aliceId, "PA_1")).andExpect(status().isOk());
        String event = bobInbox.next("voice.changed");
        assertThat(read(event, "$.data.channelId")).isEqualTo(voice);
        assertThat(read(event, "$.data.participants[0]")).isEqualTo(aliceId);
        call("GET", bob, "/api/v1/servers/" + server + "/voice", null)
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.channels['" + voice + "'][0]").value(aliceId));

        // Rejoining from another device replaces the participant; the old one's "left" must not remove her.
        webhook(participantEvent("participant_joined", voice, aliceId, "PA_2")).andExpect(status().isOk());
        webhook(participantEvent("participant_left", voice, aliceId, "PA_1")).andExpect(status().isOk());
        bobInbox.expectNothing();

        webhook(participantEvent("participant_left", voice, aliceId, "PA_2")).andExpect(status().isOk());
        assertThat(read(bobInbox.next("voice.changed"), "$.data.participants.length()")).isEqualTo("0");
        call("GET", bob, "/api/v1/servers/" + server + "/voice", null)
                .andExpect(jsonPath("$.channels").isEmpty());

        webhook(participantEvent("participant_joined", voice, aliceId, "PA_3")).andExpect(status().isOk());
        bobInbox.next("voice.changed");
        webhook("{\"event\":\"room_finished\",\"room\":{\"name\":\"" + voice + "\"}}").andExpect(status().isOk());
        assertThat(read(bobInbox.next("voice.changed"), "$.data.participants.length()")).isEqualTo("0");
    }

    @Test
    void unsignedOrTamperedWebhooksAreRejected() throws Exception {
        String alice = tokenFor("alice");
        String server = read(createServer(alice, "Club"), "$.id");
        String voice = voiceChannelId(alice, server);
        String body = participantEvent("participant_joined", voice, userId(alice).toString(), "PA_1");

        mockMvc.perform(post(LiveKitWebhookController.PATH).contentType("application/webhook+json").content(body))
                .andExpect(status().isUnauthorized());
        mockMvc.perform(post(LiveKitWebhookController.PATH)
                        .contentType("application/webhook+json")
                        .header(HttpHeaders.AUTHORIZATION, sign(body))
                        .content(body.replace("PA_1", "PA_9")))
                .andExpect(status().isUnauthorized());
        SecretKey other = Keys.hmacShaKeyFor("someone-elses-secret-someone-elses-secret".getBytes(StandardCharsets.UTF_8));
        mockMvc.perform(post(LiveKitWebhookController.PATH)
                        .contentType("application/webhook+json")
                        .header(HttpHeaders.AUTHORIZATION, sign(body, other))
                        .content(body))
                .andExpect(status().isUnauthorized());
        String neverExpires = Jwts.builder().issuer(KEY).claim("sha256", LiveKitTokens.sha256(body))
                .signWith(SECRET, Jwts.SIG.HS256).compact();
        mockMvc.perform(post(LiveKitWebhookController.PATH)
                        .contentType("application/webhook+json")
                        .header(HttpHeaders.AUTHORIZATION, neverExpires)
                        .content(body))
                .andExpect(status().isUnauthorized());
        call("GET", alice, "/api/v1/servers/" + server + "/voice", null).andExpect(jsonPath("$.channels").isEmpty());
    }

    private String voiceChannelId(String token, String serverId) throws Exception {
        String channels = call("GET", token, "/api/v1/servers/" + serverId + "/channels", null)
                .andReturn().getResponse().getContentAsString();
        return first(channels, "$[?(@.type == 'VOICE')].id");
    }

    private UUID userId(String token) {
        return jwtService.parseAccessToken(token).userId();
    }

    private static String participantEvent(String event, String room, String identity, String sid) {
        return """
                {"event":"%s","room":{"name":"%s","sid":"RM_1"},"participant":{"sid":"%s","identity":"%s"},
                 "id":"EV_%s","createdAt":"1700000000"}""".formatted(event, room, sid, identity, UUID.randomUUID());
    }

    private org.springframework.test.web.servlet.ResultActions webhook(String body) throws Exception {
        return mockMvc.perform(post(LiveKitWebhookController.PATH)
                .contentType("application/webhook+json")
                .header(HttpHeaders.AUTHORIZATION, sign(body))
                .content(body));
    }

    private static String sign(String body) {
        return sign(body, SECRET);
    }

    /** What LiveKit sends: a token from our key whose sha256 claim is the body's digest. */
    private static String sign(String body, SecretKey key) {
        return Jwts.builder()
                .issuer(KEY)
                .claim("sha256", LiveKitTokens.sha256(body))
                .expiration(Date.from(Instant.now().plusSeconds(300)))
                .signWith(key, Jwts.SIG.HS256)
                .compact();
    }
}
