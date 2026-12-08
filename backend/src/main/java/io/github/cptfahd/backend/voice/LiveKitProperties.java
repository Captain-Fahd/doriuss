package io.github.cptfahd.backend.voice;

import org.springframework.boot.context.properties.ConfigurationProperties;

import java.time.Duration;

/**
 * LiveKit settings, bound from {@code app.livekit.*}.
 *
 * @param url       where clients connect, e.g. {@code ws://localhost:7880} or {@code wss://<project>.livekit.cloud}
 * @param apiKey    the key LiveKit knows the backend by; it is the issuer of every token
 * @param apiSecret HMAC key for tokens and webhook signatures; at least 32 bytes. Empty means voice is off.
 * @param tokenTtl  how long a join token is valid. It only gates joining: a call already in progress isn't cut off.
 */
@ConfigurationProperties(prefix = "app.livekit")
public record LiveKitProperties(String url, String apiKey, String apiSecret, Duration tokenTtl) {

    public boolean configured() {
        return url != null && !url.isBlank() && apiKey != null && !apiKey.isBlank()
                && apiSecret != null && !apiSecret.isBlank();
    }
}
