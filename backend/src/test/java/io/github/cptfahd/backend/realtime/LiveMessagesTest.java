package io.github.cptfahd.backend.realtime;

import io.github.cptfahd.backend.support.RealtimeIntegrationTest;
import org.junit.jupiter.api.Test;
import org.springframework.messaging.simp.stomp.StompSession;

import java.util.UUID;
import java.util.concurrent.CountDownLatch;
import java.util.concurrent.ExecutionException;
import java.util.concurrent.TimeUnit;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

class LiveMessagesTest extends RealtimeIntegrationTest {

    @Test
    void connectWithoutAValidTokenIsRefused() {
        assertThatThrownBy(() -> connect(null)).isInstanceOf(ExecutionException.class);
        assertThatThrownBy(() -> connect("not.a.jwt")).isInstanceOf(ExecutionException.class);
    }

    @Test
    void membersReceiveMessageEvents() throws Exception {
        String alice = tokenFor("alice");
        String bob = tokenFor("bob");
        String serverJson = createServer(alice, "Club");
        join(bob, serverJson);
        String general = generalChannelId(alice, read(serverJson, "$.id"));

        Inbox bobInbox = subscribe(connect(bob), Topics.channel(UUID.fromString(general)));

        String sent = call("POST", alice, "/api/v1/channels/" + general + "/messages", "{\"content\": \"hi bob\"}")
                .andExpect(status().isCreated())
                .andReturn().getResponse().getContentAsString();
        String id = read(sent, "$.id");

        String created = bobInbox.next();
        assertThat(read(created, "$.type")).isEqualTo("message.created");
        assertThat(read(created, "$.data.id")).isEqualTo(id);
        assertThat(read(created, "$.data.content")).isEqualTo("hi bob");
        assertThat(read(created, "$.data.author.username")).isEqualTo("alice");
        assertThat(read(created, "$.data.createdAt")).isEqualTo(read(sent, "$.createdAt"));

        call("PATCH", alice, "/api/v1/messages/" + id, "{\"content\": \"hi Bob\"}").andExpect(status().isOk());
        String updated = bobInbox.next();
        assertThat(read(updated, "$.type")).isEqualTo("message.updated");
        assertThat(read(updated, "$.data.content")).isEqualTo("hi Bob");

        call("DELETE", alice, "/api/v1/messages/" + id, null).andExpect(status().isNoContent());
        String deleted = bobInbox.next();
        assertThat(read(deleted, "$.type")).isEqualTo("message.deleted");
        assertThat(read(deleted, "$.data.id")).isEqualTo(id);
        assertThat(read(deleted, "$.data.channelId")).isEqualTo(general);
    }

    @Test
    void failedSendsAreNotBroadcast() throws Exception {
        String alice = tokenFor("alice");
        String general = generalChannelId(alice, read(createServer(alice, "Club"), "$.id"));
        Inbox inbox = subscribe(connect(alice), Topics.channel(UUID.fromString(general)));

        call("POST", alice, "/api/v1/channels/" + general + "/messages", "{\"content\": \"\"}")
                .andExpect(status().isBadRequest());
        inbox.expectNothing();
    }

    @Test
    void nonMembersCannotSubscribe() throws Exception {
        String alice = tokenFor("alice");
        String mallory = tokenFor("mallory");
        String server = read(createServer(alice, "Club"), "$.id");
        String general = generalChannelId(alice, server);

        for (String destination : new String[]{"/topic/channels/" + general, "/topic/servers/" + server,
                "/topic/anything"}) {
            StompSession session = connect(mallory);
            session.setAutoReceipt(true);
            CountDownLatch receipt = new CountDownLatch(1);
            session.subscribe(destination, new Inbox()).addReceiptTask(receipt::countDown);
            assertThat(receipt.await(1, TimeUnit.SECONDS)).as(destination).isFalse();
        }
    }
}
