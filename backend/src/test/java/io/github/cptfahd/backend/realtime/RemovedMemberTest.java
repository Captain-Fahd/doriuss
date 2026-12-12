package io.github.cptfahd.backend.realtime;

import io.github.cptfahd.backend.support.RealtimeIntegrationTest;
import org.junit.jupiter.api.Test;
import org.springframework.messaging.simp.stomp.StompSession;

import java.util.UUID;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

/** A removed member is told on their own topic and stops hearing the server at once. */
class RemovedMemberTest extends RealtimeIntegrationTest {

    @Test
    void removedMemberIsToldAndUnsubscribed() throws Exception {
        String alice = tokenFor("alice");
        String bob = tokenFor("bob");
        UUID bobId = jwtService.parseAccessToken(bob).userId();
        String serverJson = createServer(alice, "Club");
        UUID server = UUID.fromString(read(serverJson, "$.id"));
        String general = generalChannelId(alice, server.toString());
        join(bob, serverJson);

        StompSession bobSocket = connect(bob);
        Inbox bobPersonal = subscribe(bobSocket, Topics.user(bobId));
        Inbox bobServer = subscribe(bobSocket, Topics.server(server));
        Inbox bobChannel = subscribe(bobSocket, Topics.channel(UUID.fromString(general)));
        Inbox aliceServer = subscribe(connect(alice), Topics.server(server));

        call("DELETE", alice, "/api/v1/servers/%s/members/%s".formatted(server, bobId), null)
                .andExpect(status().isNoContent());

        assertThat(read(bobPersonal.next("server.removed"), "$.data.serverId")).isEqualTo(server.toString());
        aliceServer.next("members.changed");
        // The removal's own members.changed may still reach Bob; anything later must not.
        Thread.sleep(300);
        bobServer.clear();
        bobChannel.clear();

        // A new message in the server reaches nobody who was removed.
        call("POST", alice, "/api/v1/channels/" + general + "/messages", "{\"content\": \"bye bob\"}")
                .andExpect(status().isCreated());
        call("PATCH", alice, "/api/v1/servers/" + server, "{\"name\": \"Club 2\"}").andExpect(status().isOk());
        bobChannel.expectNothing();
        bobServer.expectNothing();
        assertThat(bobSocket.isConnected()).isTrue();
    }

    @Test
    void leavingAlsoEndsSubscriptions() throws Exception {
        String alice = tokenFor("alice");
        String bob = tokenFor("bob");
        String serverJson = createServer(alice, "Club");
        String server = read(serverJson, "$.id");
        String general = generalChannelId(alice, server);
        join(bob, serverJson);
        Inbox bobChannel = subscribe(connect(bob), Topics.channel(UUID.fromString(general)));

        call("DELETE", bob, "/api/v1/servers/" + server + "/members/me", null).andExpect(status().isNoContent());
        Thread.sleep(300); // the unsubscribe travels through Redis
        call("POST", alice, "/api/v1/channels/" + general + "/messages", "{\"content\": \"hi\"}")
                .andExpect(status().isCreated());
        bobChannel.expectNothing();
    }

    @Test
    void nobodyHearsSomeoneElsesTopic() throws Exception {
        String alice = tokenFor("alice");
        UUID bobId = jwtService.parseAccessToken(tokenFor("bob")).userId();
        StompSession socket = connect(alice);

        assertThatThrownBy(() -> subscribe(socket, Topics.user(bobId))).isInstanceOf(AssertionError.class);
    }
}
