package io.github.cptfahd.backend.auth;

import io.github.cptfahd.backend.support.ApiIntegrationTest;
import org.junit.jupiter.api.Test;
import org.mockito.ArgumentCaptor;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.test.context.bean.override.mockito.MockitoBean;

import java.time.Duration;
import java.time.OffsetDateTime;

import static org.assertj.core.api.Assertions.assertThat;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.anyString;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.Mockito.*;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

class PasswordResetTest extends ApiIntegrationTest {

    @MockitoBean
    PasswordResetMailer mailer;
    @Autowired
    PasswordResetRepository resets;

    private void register(String username) throws Exception {
        call("POST", null, "/api/v1/auth/register", """
                {"username": "%s", "email": "%s@example.com", "password": "Password123"}""".formatted(username, username))
                .andExpect(status().isCreated());
    }

    private String login(String username, String password, int expected) throws Exception {
        return call("POST", null, "/api/v1/auth/login", """
                {"email": "%s@example.com", "password": "%s"}""".formatted(username, password))
                .andExpect(status().is(expected))
                .andReturn().getResponse().getContentAsString();
    }

    private void requestReset(String email) throws Exception {
        call("POST", null, "/api/v1/auth/password-reset", "{\"email\": \"%s\"}".formatted(email))
                .andExpect(status().isAccepted());
    }

    /** The code from the email that went to {@code email}. */
    private String emailedCode(String email) {
        ArgumentCaptor<String> code = ArgumentCaptor.forClass(String.class);
        verify(mailer, timeout(5000)).send(eq(email), anyString(), code.capture(), any(Duration.class));
        return code.getValue();
    }

    private void confirm(String code, String password, int expected) throws Exception {
        call("POST", null, "/api/v1/auth/password-reset/confirm",
                "{\"code\": \"%s\", \"newPassword\": \"%s\"}".formatted(code, password))
                .andExpect(status().is(expected));
    }

    @Test
    void resetWithTheEmailedCodeChangesThePasswordAndSignsOutEverywhere() throws Exception {
        register("ann");
        String access = read(login("ann", "Password123", 200), "$.accessToken");

        requestReset("ANN@example.com");
        String code = emailedCode("ann@example.com");
        assertThat(code).matches("[A-Z2-9]{4}-[A-Z2-9]{4}-[A-Z2-9]{4}");
        assertThat(resets.findAll()).allSatisfy(r -> assertThat(r.getCodeHash()).doesNotContain(code));

        // Lowercase and without dashes still works.
        confirm(code.replace("-", " ").toLowerCase(), "NewPassword456", 204);

        login("ann", "Password123", 401);
        login("ann", "NewPassword456", 200);
        call("GET", access, "/api/v1/users/me", null).andExpect(status().isUnauthorized());
    }

    @Test
    void unknownAddressGetsTheSameAnswerAndNoEmail() throws Exception {
        requestReset("ghost@example.com");
        verify(mailer, after(300).never()).send(anyString(), anyString(), anyString(), any());
    }

    @Test
    void aCodeWorksOnce() throws Exception {
        register("ann");
        requestReset("ann@example.com");
        String code = emailedCode("ann@example.com");

        confirm(code, "NewPassword456", 204);
        call("POST", null, "/api/v1/auth/password-reset/confirm",
                "{\"code\": \"%s\", \"newPassword\": \"Another789x\"}".formatted(code))
                .andExpect(status().isBadRequest())
                .andExpect(jsonPath("$.errors.code").value("is wrong or has expired"));
    }

    @Test
    void askingAgainReplacesTheOldCode() throws Exception {
        register("ann");
        requestReset("ann@example.com");
        String first = emailedCode("ann@example.com");
        clearInvocations(mailer);
        requestReset("ann@example.com");
        String second = emailedCode("ann@example.com");

        confirm(first, "NewPassword456", 400);
        confirm(second, "NewPassword456", 204);
    }

    @Test
    void expiredCodeIsRefused() throws Exception {
        register("ann");
        requestReset("ann@example.com");
        String code = emailedCode("ann@example.com");
        PasswordReset reset = resets.findAll().getFirst();
        reset.setExpiresAt(OffsetDateTime.now().minusMinutes(1));
        resets.save(reset);

        confirm(code, "NewPassword456", 400);
        login("ann", "Password123", 200);
    }

    @Test
    void wrongCodeAndWeakPasswordAreRefused() throws Exception {
        register("ann");
        requestReset("ann@example.com");
        String code = emailedCode("ann@example.com");

        confirm("AAAA-BBBB-CCCC", "NewPassword456", 400);
        call("POST", null, "/api/v1/auth/password-reset/confirm",
                "{\"code\": \"%s\", \"newPassword\": \"short\"}".formatted(code))
                .andExpect(status().isBadRequest())
                .andExpect(jsonPath("$.errors.newPassword").exists());
        confirm(code, "NewPassword456", 204);
    }
}
