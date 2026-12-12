package io.github.cptfahd.backend.servers;

import io.github.cptfahd.backend.support.ApiIntegrationTest;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;

import java.util.UUID;

import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

/** Roles (owner, admin, member), removing members, and handing over ownership. */
class MemberManagementTest extends ApiIntegrationTest {

    String owner, admin, member, other, outsider;
    String serverJson, server;

    @BeforeEach
    void setUpServer() throws Exception {
        owner = tokenFor("owner");
        admin = tokenFor("admin");
        member = tokenFor("member");
        other = tokenFor("other");
        outsider = tokenFor("outsider");
        serverJson = createServer(owner, "Club");
        server = read(serverJson, "$.id");
        join(admin, serverJson);
        join(member, serverJson);
        join(other, serverJson);
        setRole(owner, admin, "ADMIN").andExpect(status().isOk());
    }

    private String id(String token) {
        return jwtService.parseAccessToken(token).userId().toString();
    }

    private org.springframework.test.web.servlet.ResultActions setRole(String as, String target, String role)
            throws Exception {
        return call("PATCH", as, "/api/v1/servers/%s/members/%s".formatted(server, id(target)),
                "{\"role\": \"%s\"}".formatted(role));
    }

    private org.springframework.test.web.servlet.ResultActions remove(String as, String target) throws Exception {
        return call("DELETE", as, "/api/v1/servers/%s/members/%s".formatted(server, id(target)), null);
    }

    private String roleOf(String token) throws Exception {
        String members = call("GET", owner, "/api/v1/servers/" + server + "/members", null)
                .andReturn().getResponse().getContentAsString();
        return first(members, "$[?(@.userId == '%s')].role".formatted(id(token)));
    }

    @Test
    void ownerMakesAndUnmakesAdmins() throws Exception {
        setRole(owner, member, "ADMIN")
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.role").value("ADMIN"))
                .andExpect(jsonPath("$.userId").value(id(member)));
        // Admins manage the server...
        call("PATCH", member, "/api/v1/servers/" + server, "{\"name\": \"Club 2\"}").andExpect(status().isOk());

        setRole(owner, member, "MEMBER").andExpect(status().isOk());
        assertThat(roleOf(member)).isEqualTo("MEMBER");
        call("PATCH", member, "/api/v1/servers/" + server, "{\"name\": \"Club 3\"}").andExpect(status().isForbidden());
    }

    @Test
    void onlyTheOwnerChangesRoles() throws Exception {
        setRole(admin, member, "ADMIN").andExpect(status().isForbidden());
        setRole(member, other, "ADMIN").andExpect(status().isForbidden());
        setRole(outsider, member, "ADMIN").andExpect(status().isNotFound());
        assertThat(roleOf(member)).isEqualTo("MEMBER");
    }

    @Test
    void ownershipIsNotARole() throws Exception {
        setRole(owner, member, "OWNER")
                .andExpect(status().isBadRequest())
                .andExpect(jsonPath("$.errors.role").exists());
        setRole(owner, owner, "MEMBER").andExpect(status().isConflict());
        setRole(owner, member, "SUPERUSER").andExpect(status().isBadRequest());
        call("PATCH", owner, "/api/v1/servers/%s/members/%s".formatted(server, UUID.randomUUID()),
                "{\"role\": \"ADMIN\"}")
                .andExpect(status().isNotFound())
                .andExpect(jsonPath("$.errors.member").exists());
    }

    @Test
    void adminRemovesAMemberWhoThenLosesAccess() throws Exception {
        remove(admin, member).andExpect(status().isNoContent());

        call("GET", member, "/api/v1/servers/" + server, null).andExpect(status().isNotFound());
        String members = call("GET", owner, "/api/v1/servers/" + server + "/members", null)
                .andReturn().getResponse().getContentAsString();
        assertThat(members).doesNotContain(id(member));
        // They can come back only with an invite.
        join(member, serverJson);
    }

    @Test
    void adminsCannotRemoveAdminsOrTheOwner() throws Exception {
        setRole(owner, other, "ADMIN");
        remove(admin, other).andExpect(status().isForbidden());
        remove(admin, owner).andExpect(status().isForbidden());
        remove(member, other).andExpect(status().isForbidden());
        remove(outsider, member).andExpect(status().isNotFound());

        remove(owner, admin).andExpect(status().isNoContent());
    }

    @Test
    void nobodyRemovesThemselves() throws Exception {
        remove(admin, admin).andExpect(status().isBadRequest());
        remove(owner, owner).andExpect(status().isBadRequest());
        remove(owner, outsider).andExpect(status().isNotFound());
    }

    @Test
    void removingSomeoneReplacesTheCallKey() throws Exception {
        String before = call("GET", owner, "/api/v1/servers/" + server + "/voice/key", null)
                .andReturn().getResponse().getContentAsString();

        remove(owner, member).andExpect(status().isNoContent());

        String after = call("GET", owner, "/api/v1/servers/" + server + "/voice/key", null)
                .andReturn().getResponse().getContentAsString();
        assertThat(read(after, "$.key")).isNotEqualTo(read(before, "$.key"));
        call("GET", member, "/api/v1/servers/" + server + "/voice/key", null).andExpect(status().isNotFound());
    }

    @Test
    void ownerHandsTheServerOver() throws Exception {
        call("PUT", admin, "/api/v1/servers/" + server + "/owner", "{\"userId\": \"%s\"}".formatted(id(member)))
                .andExpect(status().isForbidden());
        call("PUT", owner, "/api/v1/servers/" + server + "/owner", "{\"userId\": \"%s\"}".formatted(id(owner)))
                .andExpect(status().isBadRequest());
        call("PUT", owner, "/api/v1/servers/" + server + "/owner", "{\"userId\": \"%s\"}".formatted(id(outsider)))
                .andExpect(status().isNotFound());

        call("PUT", owner, "/api/v1/servers/" + server + "/owner", "{\"userId\": \"%s\"}".formatted(id(member)))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.ownerId").value(id(member)));

        assertThat(roleOf(member)).isEqualTo("OWNER");
        assertThat(roleOf(owner)).isEqualTo("ADMIN");
        // The old owner can't delete it any more, and can now leave; the new one can delete it.
        call("DELETE", owner, "/api/v1/servers/" + server, null).andExpect(status().isForbidden());
        call("DELETE", owner, "/api/v1/servers/" + server + "/members/me", null).andExpect(status().isNoContent());
        call("DELETE", member, "/api/v1/servers/" + server, null).andExpect(status().isNoContent());
    }
}
