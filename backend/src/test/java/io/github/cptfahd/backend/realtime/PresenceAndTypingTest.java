package io.github.cptfahd.backend.realtime;

import io.github.cptfahd.backend.support.RealtimeIntegrationTest;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.data.redis.core.StringRedisTemplate;
import org.springframework.messaging.simp.stomp.StompSession;

import java.util.UUID;

import static org.assertj.core.api.Assertions.assertThat;
import static org.hamcrest.Matchers.containsInAnyOrder;
import static org.hamcrest.Matchers.hasSize;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

class PresenceAndTypingTest extends RealtimeIntegrationTest {

    @Autowired
    PresenceService presence;
    @Autowired
    StringRedisTemplate redis;

    private String userId(String token) {
        return jwtService.parseAccessToken(token).userId().toString();
    }

    @Test
    void connectingAndDisconnectingAnnouncesPresence() throws Exception {
        String alice = tokenFor("alice");
        String bob = tokenFor("bob");
        String serverJson = createServer(alice, "Club");
        join(bob, serverJson);
        String server = read(serverJson, "$.id");

        Inbox bobInbox = subscribe(connect(bob), Topics.server(UUID.fromString(server)));

        StompSession aliceFirst = connect(alice);
        String online = bobInbox.next("presence");
        assertThat(read(online, "$.data.userId")).isEqualTo(userId(alice));
        assertThat(read(online, "$.data.online")).isEqualTo("true");

        call("GET", bob, "/api/v1/servers/" + server + "/presence", null)
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.online", containsInAnyOrder(userId(alice), userId(bob))));

        // A second session doesn't announce again, and closing one of two keeps her online.
        StompSession aliceSecond = connect(alice);
        aliceSecond.disconnect();
        bobInbox.expectNothing();

        aliceFirst.disconnect();
        String offline = bobInbox.next("presence");
        assertThat(read(offline, "$.data.userId")).isEqualTo(userId(alice));
        assertThat(read(offline, "$.data.online")).isEqualTo("false");

        call("GET", bob, "/api/v1/servers/" + server + "/presence", null)
                .andExpect(jsonPath("$.online", hasSize(1)));
    }

    @Test
    void presenceIsForMembersOnly() throws Exception {
        String alice = tokenFor("alice");
        String server = read(createServer(alice, "Club"), "$.id");
        call("GET", tokenFor("mallory"), "/api/v1/servers/" + server + "/presence", null)
                .andExpect(status().isNotFound());
    }

    @Test
    void sessionsOfAStoppedInstanceAreSweptAway() throws Exception {
        String alice = tokenFor("alice");
        String bob = tokenFor("bob");
        String serverJson = createServer(alice, "Club");
        join(bob, serverJson);
        String server = read(serverJson, "$.id");
        Inbox bobInbox = subscribe(connect(bob), Topics.server(UUID.fromString(server)));

        // Alice is connected to an instance that stopped a minute ago without cleaning up.
        String deadInstance = "dead-" + UUID.randomUUID();
        redis.opsForSet().add("presence:user:" + userId(alice), deadInstance + ":s1");
        redis.opsForSet().add("presence:instance:" + deadInstance + ":users", userId(alice));
        redis.opsForZSet().add("presence:instances", deadInstance, System.currentTimeMillis() - 60_000);
        assertThat(presence.isOnline(UUID.fromString(userId(alice)))).isTrue();

        presence.sweep();

        assertThat(presence.isOnline(UUID.fromString(userId(alice)))).isFalse();
        String offline = bobInbox.next("presence");
        assertThat(read(offline, "$.data.userId")).isEqualTo(userId(alice));
        assertThat(read(offline, "$.data.online")).isEqualTo("false");
    }

    @Test
    void typingIsBroadcastAndThrottled() throws Exception {
        String alice = tokenFor("alice");
        String bob = tokenFor("bob");
        String serverJson = createServer(alice, "Club");
        join(bob, serverJson);
        String general = generalChannelId(alice, read(serverJson, "$.id"));
        Inbox bobInbox = subscribe(connect(bob), Topics.channel(UUID.fromString(general)));

        StompSession aliceSession = connect(alice);
        aliceSession.send("/app/channels/" + general + "/typing", new byte[0]);

        String typing = bobInbox.next();
        assertThat(read(typing, "$.type")).isEqualTo("typing");
        assertThat(read(typing, "$.data.userId")).isEqualTo(userId(alice));
        assertThat(read(typing, "$.data.username")).isEqualTo("alice");
        assertThat(read(typing, "$.data.displayName")).isEqualTo("ALICE");
        assertThat(read(typing, "$.data.channelId")).isEqualTo(general);

        aliceSession.send("/app/channels/" + general + "/typing", new byte[0]);
        bobInbox.expectNothing();
    }

    @Test
    void nonMembersCannotSendTyping() throws Exception {
        String alice = tokenFor("alice");
        String general = generalChannelId(alice, read(createServer(alice, "Club"), "$.id"));
        Inbox aliceInbox = subscribe(connect(alice), Topics.channel(UUID.fromString(general)));

        connect(tokenFor("mallory")).send("/app/channels/" + general + "/typing", new byte[0]);
        aliceInbox.expectNothing();
    }
}
