package io.github.cptfahd.backend.support;

import org.springframework.context.annotation.Import;
import com.jayway.jsonpath.JsonPath;
import io.github.cptfahd.backend.auth.JwtService;
import io.github.cptfahd.backend.auth.SessionService;
import io.github.cptfahd.backend.auth.User;
import io.github.cptfahd.backend.auth.UserRepository;
import io.github.cptfahd.backend.channels.ChannelRepository;
import io.github.cptfahd.backend.messages.MessageRepository;
import io.github.cptfahd.backend.servers.MembershipRepository;
import io.github.cptfahd.backend.servers.ServerRepository;
import org.junit.jupiter.api.BeforeEach;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.boot.testcontainers.service.connection.ServiceConnection;
import org.springframework.boot.webmvc.test.autoconfigure.AutoConfigureMockMvc;
import org.springframework.http.HttpHeaders;
import org.springframework.http.MediaType;
import org.springframework.test.context.ActiveProfiles;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.ResultActions;
import org.testcontainers.containers.PostgreSQLContainer;

import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.*;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

/**
 * Base for API tests of the servers/channels features. One Postgres container is shared by every
 * subclass (started once, stopped with the JVM), so they also share one cached Spring context.
 */
@Import(RedisContainerConfig.class)
@SpringBootTest
@ActiveProfiles("test")
@AutoConfigureMockMvc
public abstract class ApiIntegrationTest {

    @ServiceConnection
    static final PostgreSQLContainer<?> postgres = new PostgreSQLContainer<>("postgres:17");

    static {
        postgres.start();
    }

    @Autowired
    protected MockMvc mockMvc;
    @Autowired
    protected UserRepository userRepository;
    @Autowired
    protected ServerRepository serverRepository;
    @Autowired
    protected MembershipRepository membershipRepository;
    @Autowired
    protected ChannelRepository channelRepository;
    @Autowired
    protected MessageRepository messageRepository;
    @Autowired
    protected JwtService jwtService;
    @Autowired
    protected SessionService sessionService;

    @BeforeEach
    void cleanDatabase() {
        messageRepository.deleteAll();
        channelRepository.deleteAll();
        membershipRepository.deleteAll();
        serverRepository.deleteAll();
        userRepository.deleteAll();
    }

    /** Saves a user, signs them in on one device, and returns that device's access token. */
    protected String tokenFor(String username) {
        User user = userRepository.save(User.builder()
                .username(username)
                .displayName(username.toUpperCase())
                .email(username + "@example.com")
                .passwordHash("not-a-real-hash")
                .build());
        return sessionService.start(user.getId(), "test device", "127.0.0.1").accessToken();
    }

    protected ResultActions call(String method, String token, String path, String jsonBody) throws Exception {
        var request = request(org.springframework.http.HttpMethod.valueOf(method), path);
        if (token != null) request.header(HttpHeaders.AUTHORIZATION, "Bearer " + token);
        if (jsonBody != null) request.contentType(MediaType.APPLICATION_JSON).content(jsonBody);
        return mockMvc.perform(request);
    }

    /** Creates a server as the token's user and returns its JSON body. */
    protected String createServer(String token, String name) throws Exception {
        return call("POST", token, "/api/v1/servers", "{\"name\": \"%s\"}".formatted(name))
                .andExpect(status().isCreated())
                .andReturn().getResponse().getContentAsString();
    }

    /** The id of the server's default #general text channel. */
    protected String generalChannelId(String token, String serverId) throws Exception {
        String channels = call("GET", token, "/api/v1/servers/" + serverId + "/channels", null)
                .andExpect(status().isOk())
                .andReturn().getResponse().getContentAsString();
        return first(channels, "$[?(@.type == 'TEXT' && @.name == 'general')].id");
    }

    /** Joins the server by its current invite code. */
    protected void join(String token, String serverJson) throws Exception {
        call("POST", token, "/api/v1/invites/" + read(serverJson, "$.inviteCode"), null)
                .andExpect(status().isOk());
    }

    /** The first match of a filter path, which JsonPath always returns as a list. */
    protected static String first(String json, String path) {
        java.util.List<Object> matches = JsonPath.read(json, path);
        return matches.getFirst().toString();
    }

    protected static String read(String json, String path) {
        return JsonPath.read(json, path).toString();
    }
}
