package io.github.cptfahd.backend.servers;

import io.github.cptfahd.backend.support.ApiIntegrationTest;
import org.junit.jupiter.api.Test;

import java.util.UUID;

import static org.assertj.core.api.Assertions.assertThat;
import static org.hamcrest.Matchers.hasSize;
import static org.hamcrest.Matchers.notNullValue;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

class ServerControllerTest extends ApiIntegrationTest {

    @Test
    void createReturns201AndMakesCallerOwner() throws Exception {
        String alice = tokenFor("alice");

        call("POST", alice, "/api/v1/servers", "{\"name\": \"  Study Group  \"}")
                .andExpect(status().isCreated())
                .andExpect(jsonPath("$.id", notNullValue()))
                .andExpect(jsonPath("$.name").value("Study Group"))
                .andExpect(jsonPath("$.ownerId").value(userRepository.findByUsername("alice").orElseThrow().getId().toString()))
                .andExpect(jsonPath("$.inviteCode", notNullValue()));

        call("GET", alice, "/api/v1/servers", null)
                .andExpect(status().isOk())
                .andExpect(jsonPath("$", hasSize(1)))
                .andExpect(jsonPath("$[0].name").value("Study Group"));
    }

    @Test
    void createWithBlankNameReturns400() throws Exception {
        call("POST", tokenFor("alice"), "/api/v1/servers", "{\"name\": \"  \"}")
                .andExpect(status().isBadRequest())
                .andExpect(jsonPath("$.errors.name", notNullValue()));
    }

    @Test
    void requiresAuthentication() throws Exception {
        call("GET", null, "/api/v1/servers", null).andExpect(status().isUnauthorized());
        call("POST", null, "/api/v1/servers", "{\"name\": \"x\"}").andExpect(status().isUnauthorized());
    }

    @Test
    void nonMembersCannotSeeAServer() throws Exception {
        String id = read(createServer(tokenFor("alice"), "Private"), "$.id");
        String bob = tokenFor("bob");

        call("GET", bob, "/api/v1/servers", null).andExpect(jsonPath("$", hasSize(0)));
        call("GET", bob, "/api/v1/servers/" + id, null)
                .andExpect(status().isNotFound())
                .andExpect(jsonPath("$.errors.server").value("not found"));
        call("GET", bob, "/api/v1/servers/" + id + "/members", null).andExpect(status().isNotFound());
    }

    @Test
    void malformedIdReturns400() throws Exception {
        call("GET", tokenFor("alice"), "/api/v1/servers/not-a-uuid", null)
                .andExpect(status().isBadRequest())
                .andExpect(jsonPath("$.errors.serverId").value("is invalid"));
    }

    @Test
    void joinByInviteAddsAMemberOnce() throws Exception {
        String alice = tokenFor("alice");
        String server = createServer(alice, "Club");
        String id = read(server, "$.id");
        String code = read(server, "$.inviteCode");
        String bob = tokenFor("bob");

        call("POST", bob, "/api/v1/invites/" + code, null)
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.id").value(id));
        call("POST", bob, "/api/v1/invites/" + code, null).andExpect(status().isOk()); // idempotent

        call("GET", bob, "/api/v1/servers/" + id + "/members", null)
                .andExpect(status().isOk())
                .andExpect(jsonPath("$", hasSize(2)))
                .andExpect(jsonPath("$[0].username").value("alice"))
                .andExpect(jsonPath("$[0].role").value("OWNER"))
                .andExpect(jsonPath("$[1].username").value("bob"))
                .andExpect(jsonPath("$[1].role").value("MEMBER"))
                .andExpect(jsonPath("$[1].email").doesNotExist());
        call("GET", bob, "/api/v1/servers", null).andExpect(jsonPath("$", hasSize(1)));
    }

    @Test
    void unknownInviteReturns404() throws Exception {
        call("POST", tokenFor("bob"), "/api/v1/invites/nope1234", null)
                .andExpect(status().isNotFound())
                .andExpect(jsonPath("$.errors.invite").value("not found"));
    }

    @Test
    void onlyManagersCanRenameAndOnlyTheOwnerCanDelete() throws Exception {
        String alice = tokenFor("alice");
        String server = createServer(alice, "Club");
        String id = read(server, "$.id");
        String bob = tokenFor("bob");
        call("POST", bob, "/api/v1/invites/" + read(server, "$.inviteCode"), null);

        call("PATCH", bob, "/api/v1/servers/" + id, "{\"name\": \"Mine now\"}")
                .andExpect(status().isForbidden())
                .andExpect(jsonPath("$.errors.permission", notNullValue()));
        call("DELETE", bob, "/api/v1/servers/" + id, null).andExpect(status().isForbidden());

        call("PATCH", alice, "/api/v1/servers/" + id, "{\"name\": \"Renamed\"}")
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.name").value("Renamed"));
    }

    @Test
    void deleteRemovesChannelsAndMemberships() throws Exception {
        String alice = tokenFor("alice");
        String id = read(createServer(alice, "Doomed"), "$.id");

        call("DELETE", alice, "/api/v1/servers/" + id, null).andExpect(status().isNoContent());

        assertThat(serverRepository.findById(UUID.fromString(id))).isEmpty();
        assertThat(channelRepository.count()).isZero();
        assertThat(membershipRepository.count()).isZero();
    }

    @Test
    void membersCanLeaveButTheOwnerCannot() throws Exception {
        String alice = tokenFor("alice");
        String server = createServer(alice, "Club");
        String id = read(server, "$.id");
        String bob = tokenFor("bob");
        call("POST", bob, "/api/v1/invites/" + read(server, "$.inviteCode"), null);

        call("DELETE", alice, "/api/v1/servers/" + id + "/members/me", null)
                .andExpect(status().isConflict())
                .andExpect(jsonPath("$.errors.membership", notNullValue()));

        call("DELETE", bob, "/api/v1/servers/" + id + "/members/me", null).andExpect(status().isNoContent());
        call("GET", bob, "/api/v1/servers/" + id, null).andExpect(status().isNotFound());
    }

    @Test
    void resetInviteInvalidatesTheOldCode() throws Exception {
        String alice = tokenFor("alice");
        String server = createServer(alice, "Club");
        String oldCode = read(server, "$.inviteCode");

        String updated = call("POST", alice, "/api/v1/servers/" + read(server, "$.id") + "/invite", null)
                .andExpect(status().isOk())
                .andReturn().getResponse().getContentAsString();

        assertThat(read(updated, "$.inviteCode")).isNotEqualTo(oldCode);
        call("POST", tokenFor("bob"), "/api/v1/invites/" + oldCode, null).andExpect(status().isNotFound());
    }
}
