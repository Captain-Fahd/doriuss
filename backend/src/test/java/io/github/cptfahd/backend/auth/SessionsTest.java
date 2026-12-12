package io.github.cptfahd.backend.auth;

import io.github.cptfahd.backend.support.ApiIntegrationTest;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.security.crypto.password.PasswordEncoder;

import java.time.OffsetDateTime;
import java.util.UUID;

import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

/** Revocable sessions: refresh rotation and reuse detection, logout, the device list, password changes. */
class SessionsTest extends ApiIntegrationTest {

    @Autowired
    PasswordEncoder passwordEncoder;
    @Autowired
    SessionRepository sessionRepository;

    private record Login(String access, String refresh) {
    }

    private void register(String username) throws Exception {
        call("POST", null, "/api/v1/auth/register", """
                {"username": "%s", "email": "%s@example.com", "password": "Password123"}""".formatted(username, username))
                .andExpect(status().isCreated());
    }

    private Login login(String username, String device) throws Exception {
        String json = call("POST", null, "/api/v1/auth/login", """
                {"email": "%s@example.com", "password": "Password123", "deviceName": "%s"}""".formatted(username, device))
                .andExpect(status().isOk())
                .andReturn().getResponse().getContentAsString();
        return new Login(read(json, "$.accessToken"), read(json, "$.refreshToken"));
    }

    private String refresh(String refreshToken, int expectedStatus) throws Exception {
        return call("POST", null, "/api/v1/auth/refresh", "{\"refreshToken\": \"%s\"}".formatted(refreshToken))
                .andExpect(status().is(expectedStatus))
                .andReturn().getResponse().getContentAsString();
    }

    private void expectSignedIn(String access, boolean signedIn) throws Exception {
        call("GET", access, "/api/v1/users/me", null).andExpect(status().is(signedIn ? 200 : 401));
    }

    @Test
    void refreshRotatesTheRefreshToken() throws Exception {
        register("ann");
        Login first = login("ann", "Laptop");

        String json = refresh(first.refresh(), 200);
        String nextRefresh = read(json, "$.refreshToken");
        assertThat(nextRefresh).isNotEqualTo(first.refresh());
        assertThat(read(json, "$.expiresIn")).isEqualTo("900");
        expectSignedIn(read(json, "$.accessToken"), true);
        // The old access token stays valid until it expires: same session.
        expectSignedIn(first.access(), true);

        refresh(nextRefresh, 200);
    }

    @Test
    void reusingAnOldRefreshTokenRevokesTheSession() throws Exception {
        register("ann");
        Login stolen = login("ann", "Laptop");
        String json = refresh(stolen.refresh(), 200);

        // Someone replays the token that was already swapped: the whole session ends.
        refresh(stolen.refresh(), 401);

        expectSignedIn(read(json, "$.accessToken"), false);
        refresh(read(json, "$.refreshToken"), 401);
    }

    @Test
    void unknownRefreshTokenIs401() throws Exception {
        refresh("not-a-real-token", 401);
        call("POST", null, "/api/v1/auth/refresh", "{}").andExpect(status().isBadRequest());
    }

    @Test
    void expiredSessionCannotRefresh() throws Exception {
        register("ann");
        Login login = login("ann", "Laptop");
        AuthSession session = sessionRepository.findAll().getFirst();
        session.setExpiresAt(OffsetDateTime.now().minusMinutes(1));
        sessionRepository.save(session);

        refresh(login.refresh(), 401);
        expectSignedIn(login.access(), false);
    }

    @Test
    void logoutEndsOnlyThatDevice() throws Exception {
        register("ann");
        Login laptop = login("ann", "Laptop");
        Login phone = login("ann", "Phone");

        call("POST", null, "/api/v1/auth/logout", "{\"refreshToken\": \"%s\"}".formatted(laptop.refresh()))
                .andExpect(status().isNoContent());

        expectSignedIn(laptop.access(), false);
        refresh(laptop.refresh(), 401);
        expectSignedIn(phone.access(), true);
        // Logging out twice, or with a bad token, is harmless.
        call("POST", null, "/api/v1/auth/logout", "{\"refreshToken\": \"%s\"}".formatted(laptop.refresh()))
                .andExpect(status().isNoContent());
    }

    @Test
    void deviceListShowsActiveSessionsAndMarksThisOne() throws Exception {
        register("ann");
        Login laptop = login("ann", "Laptop");
        login("ann", "Phone");
        Login gone = login("ann", "Old tablet");
        call("POST", null, "/api/v1/auth/logout", "{\"refreshToken\": \"%s\"}".formatted(gone.refresh()));

        String json = call("GET", laptop.access(), "/api/v1/sessions", null)
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.length()").value(2))
                .andExpect(jsonPath("$[0].refreshHash").doesNotExist())
                .andReturn().getResponse().getContentAsString();
        assertThat(read(json, "$[?(@.current == true)].deviceName")).contains("Laptop");
        assertThat(read(json, "$[?(@.current == false)].deviceName")).contains("Phone");
    }

    @Test
    void revokingADeviceSignsItOut() throws Exception {
        register("ann");
        Login laptop = login("ann", "Laptop");
        Login phone = login("ann", "Phone");
        String phoneId = first(call("GET", laptop.access(), "/api/v1/sessions", null)
                .andReturn().getResponse().getContentAsString(), "$[?(@.deviceName == 'Phone')].id");

        call("DELETE", laptop.access(), "/api/v1/sessions/" + phoneId, null).andExpect(status().isNoContent());

        expectSignedIn(phone.access(), false);
        refresh(phone.refresh(), 401);
        expectSignedIn(laptop.access(), true);
    }

    @Test
    void cannotRevokeSomeoneElsesSession() throws Exception {
        register("ann");
        register("bob");
        Login ann = login("ann", "Laptop");
        Login bob = login("bob", "Laptop");
        String bobsId = read(call("GET", bob.access(), "/api/v1/sessions", null)
                .andReturn().getResponse().getContentAsString(), "$[0].id");

        call("DELETE", ann.access(), "/api/v1/sessions/" + bobsId, null).andExpect(status().isNotFound());
        call("DELETE", ann.access(), "/api/v1/sessions/" + UUID.randomUUID(), null).andExpect(status().isNotFound());
        expectSignedIn(bob.access(), true);
    }

    @Test
    void signOutEverywhereElseKeepsThisDevice() throws Exception {
        register("ann");
        Login laptop = login("ann", "Laptop");
        Login phone = login("ann", "Phone");
        Login tablet = login("ann", "Tablet");

        call("DELETE", laptop.access(), "/api/v1/sessions", null).andExpect(status().isNoContent());

        expectSignedIn(laptop.access(), true);
        expectSignedIn(phone.access(), false);
        expectSignedIn(tablet.access(), false);
    }

    @Test
    void changingThePasswordNeedsTheCurrentOneAndSignsOutOtherDevices() throws Exception {
        register("ann");
        Login laptop = login("ann", "Laptop");
        Login phone = login("ann", "Phone");

        call("PUT", laptop.access(), "/api/v1/users/me/password",
                "{\"currentPassword\": \"not-it\", \"newPassword\": \"NewPassword456\"}") // ggignore: test value
                .andExpect(status().isBadRequest())
                .andExpect(jsonPath("$.errors.currentPassword").value("is incorrect"));
        call("PUT", laptop.access(), "/api/v1/users/me/password",
                "{\"currentPassword\": \"Password123\", \"newPassword\": \"short\"}")
                .andExpect(status().isBadRequest())
                .andExpect(jsonPath("$.errors.newPassword").exists());
        expectSignedIn(phone.access(), true);

        call("PUT", laptop.access(), "/api/v1/users/me/password",
                "{\"currentPassword\": \"Password123\", \"newPassword\": \"NewPassword456\"}")
                .andExpect(status().isNoContent());

        expectSignedIn(laptop.access(), true);
        expectSignedIn(phone.access(), false);
        User ann = userRepository.findByEmail("ann@example.com").orElseThrow();
        assertThat(passwordEncoder.matches("NewPassword456", ann.getPasswordHash())).isTrue();
    }

    @Test
    void deviceNameIsCleanedAndDefaulted() throws Exception {
        register("ann");
        String json = call("POST", null, "/api/v1/auth/login",
                "{\"email\": \"ann@example.com\", \"password\": \"Password123\"}")
                .andExpect(status().isOk()).andReturn().getResponse().getContentAsString();

        call("GET", read(json, "$.accessToken"), "/api/v1/sessions", null)
                .andExpect(jsonPath("$[0].deviceName").value("Unknown device"));
    }
}
