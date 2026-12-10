package io.github.cptfahd.backend.channels;

import io.github.cptfahd.backend.support.ApiIntegrationTest;
import org.junit.jupiter.api.Test;

import static org.hamcrest.Matchers.hasSize;
import static org.hamcrest.Matchers.notNullValue;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

class ChannelControllerTest extends ApiIntegrationTest {

    @Test
    void newServerHasDefaultTextAndVoiceChannels() throws Exception {
        String alice = tokenFor("alice");
        String id = read(createServer(alice, "Club"), "$.id");

        call("GET", alice, "/api/v1/servers/" + id + "/channels", null)
                .andExpect(status().isOk())
                .andExpect(jsonPath("$", hasSize(2)))
                .andExpect(jsonPath("$[0].name").value("general"))
                .andExpect(jsonPath("$[0].type").value("TEXT"))
                .andExpect(jsonPath("$[0].position").value(0))
                .andExpect(jsonPath("$[0].serverId").value(id))
                .andExpect(jsonPath("$[1].name").value("General"))
                .andExpect(jsonPath("$[1].type").value("VOICE"))
                .andExpect(jsonPath("$[1].position").value(1));
    }

    @Test
    void createAppendsAndNormalizesTextNames() throws Exception {
        String alice = tokenFor("alice");
        String id = read(createServer(alice, "Club"), "$.id");

        call("POST", alice, "/api/v1/servers/" + id + "/channels", "{\"name\": \" Off  Topic \", \"type\": \"TEXT\"}")
                .andExpect(status().isCreated())
                .andExpect(jsonPath("$.id", notNullValue()))
                .andExpect(jsonPath("$.name").value("off-topic"))
                .andExpect(jsonPath("$.position").value(2));
        call("POST", alice, "/api/v1/servers/" + id + "/channels", "{\"name\": \"Gaming Room\", \"type\": \"VOICE\"}")
                .andExpect(status().isCreated())
                .andExpect(jsonPath("$.name").value("Gaming Room"))
                .andExpect(jsonPath("$.position").value(3));

        call("GET", alice, "/api/v1/servers/" + id + "/channels", null).andExpect(jsonPath("$", hasSize(4)));
    }

    @Test
    void createValidatesNameAndType() throws Exception {
        String alice = tokenFor("alice");
        String id = read(createServer(alice, "Club"), "$.id");

        call("POST", alice, "/api/v1/servers/" + id + "/channels", "{\"name\": \"\"}")
                .andExpect(status().isBadRequest())
                .andExpect(jsonPath("$.errors.name", notNullValue()))
                .andExpect(jsonPath("$.errors.type", notNullValue()));
        call("POST", alice, "/api/v1/servers/" + id + "/channels", "{\"name\": \"x\", \"type\": \"VIDEO\"}")
                .andExpect(status().isBadRequest())
                .andExpect(jsonPath("$.errors.body", notNullValue()));
    }

    @Test
    void renameAndDelete() throws Exception {
        String alice = tokenFor("alice");
        String id = read(createServer(alice, "Club"), "$.id");
        String channel = call("POST", alice, "/api/v1/servers/" + id + "/channels", "{\"name\": \"memes\", \"type\": \"TEXT\"}")
                .andReturn().getResponse().getContentAsString();
        String channelId = read(channel, "$.id");

        call("PATCH", alice, "/api/v1/channels/" + channelId, "{\"name\": \"Good Memes\"}")
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.name").value("good-memes"));

        call("DELETE", alice, "/api/v1/channels/" + channelId, null).andExpect(status().isNoContent());
        call("GET", alice, "/api/v1/servers/" + id + "/channels", null).andExpect(jsonPath("$", hasSize(2)));
        call("DELETE", alice, "/api/v1/channels/" + channelId, null).andExpect(status().isNotFound());
    }

    @Test
    void membersCanListButNotManage() throws Exception {
        String alice = tokenFor("alice");
        String server = createServer(alice, "Club");
        String id = read(server, "$.id");
        String bob = tokenFor("bob");
        call("POST", bob, "/api/v1/invites/" + read(server, "$.inviteCode"), null);
        String general = read(call("GET", bob, "/api/v1/servers/" + id + "/channels", null)
                .andExpect(status().isOk())
                .andReturn().getResponse().getContentAsString(), "$[0].id");

        call("POST", bob, "/api/v1/servers/" + id + "/channels", "{\"name\": \"x\", \"type\": \"TEXT\"}")
                .andExpect(status().isForbidden());
        call("PATCH", bob, "/api/v1/channels/" + general, "{\"name\": \"x\"}").andExpect(status().isForbidden());
        call("DELETE", bob, "/api/v1/channels/" + general, null).andExpect(status().isForbidden());
    }

    @Test
    void nonMembersGet404() throws Exception {
        String alice = tokenFor("alice");
        String id = read(createServer(alice, "Club"), "$.id");
        String general = read(call("GET", alice, "/api/v1/servers/" + id + "/channels", null)
                .andReturn().getResponse().getContentAsString(), "$[0].id");
        String eve = tokenFor("eve");

        call("GET", eve, "/api/v1/servers/" + id + "/channels", null).andExpect(status().isNotFound());
        call("PATCH", eve, "/api/v1/channels/" + general, "{\"name\": \"pwned\"}")
                .andExpect(status().isNotFound())
                .andExpect(jsonPath("$.errors.channel").value("not found"));
    }
}
