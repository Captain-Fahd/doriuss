package io.github.cptfahd.backend.realtime;

import io.github.cptfahd.backend.support.RealtimeIntegrationTest;
import org.junit.jupiter.api.Test;
import org.springframework.messaging.simp.stomp.StompSession;

import java.util.UUID;

import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

/** Revoking a session closes that device's live connection, and nobody else's. */
class RevokedConnectionsTest extends RealtimeIntegrationTest {

    @Test
    void revokedDeviceIsDisconnectedAndCannotReconnect() throws Exception {
        String laptop = tokenFor("ann");
        UUID annId = jwtService.parseAccessToken(laptop).userId();
        String phone = sessionService.start(annId, "Phone", null).accessToken();
        StompSession laptopSocket = connect(laptop);
        StompSession phoneSocket = connect(phone);

        // From the laptop: sign out everywhere else.
        call("DELETE", laptop, "/api/v1/sessions", null).andExpect(status().isNoContent());

        for (int i = 0; i < 50 && phoneSocket.isConnected(); i++) Thread.sleep(100);
        assertThat(phoneSocket.isConnected()).as("the revoked device's socket closes").isFalse();
        assertThat(laptopSocket.isConnected()).isTrue();
        org.assertj.core.api.Assertions.assertThatThrownBy(() -> connect(phone)).isInstanceOf(Exception.class);
    }
}
