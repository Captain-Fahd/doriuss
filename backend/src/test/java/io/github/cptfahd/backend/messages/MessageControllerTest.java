package io.github.cptfahd.backend.messages;

import io.github.cptfahd.backend.support.ApiIntegrationTest;
import org.junit.jupiter.api.Test;

import static org.hamcrest.Matchers.hasSize;
import static org.hamcrest.Matchers.notNullValue;
import static org.hamcrest.Matchers.nullValue;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

class MessageControllerTest extends ApiIntegrationTest {

    private String send(String token, String channelId, String content) throws Exception {
        return call("POST", token, "/api/v1/channels/" + channelId + "/messages",
                "{\"content\": \"%s\"}".formatted(content))
                .andExpect(status().isCreated())
                .andReturn().getResponse().getContentAsString();
    }

    @Test
    void sendReturnsTheMessageWithItsAuthor() throws Exception {
        String alice = tokenFor("alice");
        String server = read(createServer(alice, "Club"), "$.id");
        String general = generalChannelId(alice, server);

        call("POST", alice, "/api/v1/channels/" + general + "/messages", "{\"content\": \"  hello  \"}")
                .andExpect(status().isCreated())
                .andExpect(jsonPath("$.id", notNullValue()))
                .andExpect(jsonPath("$.channelId").value(general))
                .andExpect(jsonPath("$.content").value("hello"))
                .andExpect(jsonPath("$.author.username").value("alice"))
                .andExpect(jsonPath("$.author.displayName").value("ALICE"))
                .andExpect(jsonPath("$.author.email").doesNotExist())
                .andExpect(jsonPath("$.createdAt", notNullValue()))
                .andExpect(jsonPath("$.editedAt", nullValue()));
    }

    @Test
    void sendValidatesContent() throws Exception {
        String alice = tokenFor("alice");
        String general = generalChannelId(alice, read(createServer(alice, "Club"), "$.id"));

        call("POST", alice, "/api/v1/channels/" + general + "/messages", "{\"content\": \"   \"}")
                .andExpect(status().isBadRequest())
                .andExpect(jsonPath("$.errors.content", notNullValue()));
        call("POST", alice, "/api/v1/channels/" + general + "/messages",
                "{\"content\": \"%s\"}".formatted("x".repeat(4001)))
                .andExpect(status().isBadRequest())
                .andExpect(jsonPath("$.errors.content", notNullValue()));
    }

    @Test
    void voiceChannelsHaveNoMessages() throws Exception {
        String alice = tokenFor("alice");
        String server = read(createServer(alice, "Club"), "$.id");
        String channels = call("GET", alice, "/api/v1/servers/" + server + "/channels", null)
                .andReturn().getResponse().getContentAsString();
        String voice = first(channels, "$[?(@.type == 'VOICE')].id");

        call("POST", alice, "/api/v1/channels/" + voice + "/messages", "{\"content\": \"hi\"}")
                .andExpect(status().isBadRequest())
                .andExpect(jsonPath("$.errors.channel", notNullValue()));
        call("GET", alice, "/api/v1/channels/" + voice + "/messages", null)
                .andExpect(status().isBadRequest());
    }

    @Test
    void nonMembersGet404() throws Exception {
        String alice = tokenFor("alice");
        String mallory = tokenFor("mallory");
        String general = generalChannelId(alice, read(createServer(alice, "Club"), "$.id"));
        String message = read(send(alice, general, "secret"), "$.id");

        call("GET", mallory, "/api/v1/channels/" + general + "/messages", null).andExpect(status().isNotFound());
        call("POST", mallory, "/api/v1/channels/" + general + "/messages", "{\"content\": \"hi\"}")
                .andExpect(status().isNotFound());
        call("PATCH", mallory, "/api/v1/messages/" + message, "{\"content\": \"x\"}").andExpect(status().isNotFound());
        call("DELETE", mallory, "/api/v1/messages/" + message, null).andExpect(status().isNotFound());
        call("GET", null, "/api/v1/channels/" + general + "/messages", null).andExpect(status().isUnauthorized());
    }

    @Test
    void historyIsChronologicalAndPagesBackwards() throws Exception {
        String alice = tokenFor("alice");
        String general = generalChannelId(alice, read(createServer(alice, "Club"), "$.id"));
        for (int i = 1; i <= 5; i++) send(alice, general, "m" + i);

        String latest = call("GET", alice, "/api/v1/channels/" + general + "/messages?limit=2", null)
                .andExpect(status().isOk())
                .andExpect(jsonPath("$", hasSize(2)))
                .andExpect(jsonPath("$[0].content").value("m4"))
                .andExpect(jsonPath("$[1].content").value("m5"))
                .andReturn().getResponse().getContentAsString();

        String older = call("GET", alice,
                "/api/v1/channels/" + general + "/messages?limit=2&before=" + read(latest, "$[0].id"), null)
                .andExpect(jsonPath("$", hasSize(2)))
                .andExpect(jsonPath("$[0].content").value("m2"))
                .andExpect(jsonPath("$[1].content").value("m3"))
                .andReturn().getResponse().getContentAsString();

        call("GET", alice, "/api/v1/channels/" + general + "/messages?limit=2&before=" + read(older, "$[0].id"), null)
                .andExpect(jsonPath("$", hasSize(1)))
                .andExpect(jsonPath("$[0].content").value("m1"));

        call("GET", alice, "/api/v1/channels/" + general + "/messages", null)
                .andExpect(jsonPath("$", hasSize(5)));
    }

    @Test
    void beforeMustBeAMessageInTheChannel() throws Exception {
        String alice = tokenFor("alice");
        String general = generalChannelId(alice, read(createServer(alice, "Club"), "$.id"));
        String other = generalChannelId(alice, read(createServer(alice, "Other"), "$.id"));
        String elsewhere = read(send(alice, other, "hi"), "$.id");

        call("GET", alice, "/api/v1/channels/" + general + "/messages?before=" + elsewhere, null)
                .andExpect(status().isBadRequest())
                .andExpect(jsonPath("$.errors.before", notNullValue()));
    }

    @Test
    void onlyTheAuthorCanEdit() throws Exception {
        String alice = tokenFor("alice");
        String bob = tokenFor("bob");
        String serverJson = createServer(alice, "Club");
        join(bob, serverJson);
        String general = generalChannelId(alice, read(serverJson, "$.id"));
        String message = read(send(bob, general, "helo"), "$.id");

        call("PATCH", alice, "/api/v1/messages/" + message, "{\"content\": \"x\"}")
                .andExpect(status().isForbidden());
        call("PATCH", bob, "/api/v1/messages/" + message, "{\"content\": \"hello\"}")
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.content").value("hello"))
                .andExpect(jsonPath("$.editedAt", notNullValue()));
    }

    @Test
    void authorOrManagerCanDelete() throws Exception {
        String alice = tokenFor("alice");
        String bob = tokenFor("bob");
        String carol = tokenFor("carol");
        String serverJson = createServer(alice, "Club");
        join(bob, serverJson);
        join(carol, serverJson);
        String general = generalChannelId(alice, read(serverJson, "$.id"));
        String first = read(send(bob, general, "one"), "$.id");
        String second = read(send(bob, general, "two"), "$.id");

        call("DELETE", carol, "/api/v1/messages/" + first, null).andExpect(status().isForbidden());
        call("DELETE", bob, "/api/v1/messages/" + first, null).andExpect(status().isNoContent());
        call("DELETE", alice, "/api/v1/messages/" + second, null).andExpect(status().isNoContent());
        call("DELETE", alice, "/api/v1/messages/" + second, null).andExpect(status().isNotFound());

        call("GET", alice, "/api/v1/channels/" + general + "/messages", null).andExpect(jsonPath("$", hasSize(0)));
    }

    @Test
    void deletingTheChannelDeletesItsMessages() throws Exception {
        String alice = tokenFor("alice");
        String general = generalChannelId(alice, read(createServer(alice, "Club"), "$.id"));
        send(alice, general, "bye");

        call("DELETE", alice, "/api/v1/channels/" + general, null).andExpect(status().isNoContent());
        org.assertj.core.api.Assertions.assertThat(messageRepository.count()).isZero();
    }
}
