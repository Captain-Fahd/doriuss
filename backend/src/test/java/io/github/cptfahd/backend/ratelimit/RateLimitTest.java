package io.github.cptfahd.backend.ratelimit;

import io.github.cptfahd.backend.support.ApiIntegrationTest;
import org.junit.jupiter.api.Test;
import org.springframework.http.MediaType;
import org.springframework.test.context.TestPropertySource;
import org.springframework.test.web.servlet.ResultActions;

import java.util.UUID;
import java.util.concurrent.ThreadLocalRandom;

import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.header;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

@TestPropertySource(properties = "app.rate-limit.enabled=true")
class RateLimitTest extends ApiIntegrationTest {

    /** A fresh address per test, since counters live in the shared Redis. */
    private static String randomIp() {
        ThreadLocalRandom r = ThreadLocalRandom.current();
        return "10." + r.nextInt(256) + "." + r.nextInt(256) + "." + r.nextInt(1, 255);
    }

    private ResultActions login(String ip, String email) throws Exception {
        return mockMvc.perform(post("/api/v1/auth/login")
                .with(request -> {
                    request.setRemoteAddr(ip);
                    return request;
                })
                .contentType(MediaType.APPLICATION_JSON)
                .content("{\"email\": \"%s\", \"password\": \"wrong-password\"}".formatted(email)));
    }

    @Test
    void tooManyLoginsFromOneAddressGet429WithRetryAfter() throws Exception {
        String ip = randomIp();
        for (int i = 0; i < 10; i++) {
            login(ip, UUID.randomUUID() + "@example.com").andExpect(status().isUnauthorized());
        }
        login(ip, "ann@example.com")
                .andExpect(status().isTooManyRequests())
                .andExpect(header().exists("Retry-After"))
                .andExpect(jsonPath("$.errors.rate").exists());

        // Another address isn't affected.
        login(randomIp(), "ann@example.com").andExpect(status().isUnauthorized());
    }

    @Test
    void tooManyLoginsToOneAccountGet429FromAnyAddress() throws Exception {
        String email = UUID.randomUUID() + "@example.com";
        for (int i = 0; i < 20; i++) {
            login(randomIp(), email).andExpect(status().isUnauthorized());
        }
        login(randomIp(), email).andExpect(status().isTooManyRequests());
    }

    @Test
    void inviteCodesCannotBeGuessedQuickly() throws Exception {
        String token = tokenFor("guesser");
        String ip = randomIp();
        for (int i = 0; i < 20; i++) {
            mockMvc.perform(post("/api/v1/invites/WRONG" + i).header("Authorization", "Bearer " + token)
                            .with(request -> {
                                request.setRemoteAddr(ip);
                                return request;
                            }))
                    .andExpect(status().isNotFound());
        }
        mockMvc.perform(post("/api/v1/invites/WRONG").header("Authorization", "Bearer " + token)
                        .with(request -> {
                            request.setRemoteAddr(ip);
                            return request;
                        }))
                .andExpect(status().isTooManyRequests());
    }
}
