package io.github.cptfahd.backend.realtime;

import io.github.cptfahd.backend.support.RealtimeIntegrationTest;
import org.junit.jupiter.api.Test;

import java.util.UUID;

import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

class LiveServerEventsTest extends RealtimeIntegrationTest {

    @Test
    void serverChangesReachMembers() throws Exception {
        String alice = tokenFor("alice");
        String bob = tokenFor("bob");
        String serverJson = createServer(alice, "Club");
        String server = read(serverJson, "$.id");
        join(bob, serverJson);
        Inbox bobInbox = subscribe(connect(bob), Topics.server(UUID.fromString(server)));

        String created = call("POST", alice, "/api/v1/servers/" + server + "/channels",
                "{\"name\": \"news\", \"type\": \"TEXT\"}").andExpect(status().isCreated())
                .andReturn().getResponse().getContentAsString();
        assertThat(read(bobInbox.next("channels.changed"), "$.data.serverId")).isEqualTo(server);

        call("PATCH", alice, "/api/v1/channels/" + read(created, "$.id"), "{\"name\": \"updates\"}")
                .andExpect(status().isOk());
        bobInbox.next("channels.changed");

        call("DELETE", alice, "/api/v1/channels/" + read(created, "$.id"), null).andExpect(status().isNoContent());
        bobInbox.next("channels.changed");

        String carol = tokenFor("carol");
        join(carol, serverJson);
        bobInbox.next("members.changed");
        join(carol, serverJson); // already a member: nothing changes, nothing is sent
        call("DELETE", carol, "/api/v1/servers/" + server + "/members/me", null).andExpect(status().isNoContent());
        bobInbox.next("members.changed");

        call("PATCH", alice, "/api/v1/servers/" + server, "{\"name\": \"Club 2\"}").andExpect(status().isOk());
        bobInbox.next("server.updated");

        call("DELETE", alice, "/api/v1/servers/" + server, null).andExpect(status().isNoContent());
        bobInbox.next("server.deleted");
    }

    @Test
    void refusedChangesSendNothing() throws Exception {
        String alice = tokenFor("alice");
        String bob = tokenFor("bob");
        String serverJson = createServer(alice, "Club");
        String server = read(serverJson, "$.id");
        join(bob, serverJson);
        Inbox aliceInbox = subscribe(connect(alice), Topics.server(UUID.fromString(server)));

        call("POST", bob, "/api/v1/servers/" + server + "/channels", "{\"name\": \"x\", \"type\": \"TEXT\"}")
                .andExpect(status().isForbidden());
        aliceInbox.expectNothing();
    }
}
