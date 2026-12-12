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
 * @param apiUrl    where the backend reaches LiveKit's server API (to remove people from calls). Defaults to
 *                  {@code url} with http(s) for ws(s); in Compose the backend reaches LiveKit by its service name.
 */
@ConfigurationProperties(prefix = "app.livekit")
public record LiveKitProperties(String url, String apiKey, String apiSecret, Duration tokenTtl, String apiUrl) {

    /** The server API's base URL, e.g. {@code https://<project>.livekit.cloud}. */
    public String serverApiUrl() {
        if (apiUrl != null && !apiUrl.isBlank()) return stripSlash(apiUrl);
        if (url == null) return null;
        return stripSlash(url.replaceFirst("^ws://", "http://").replaceFirst("^wss://", "https://"));
    }

    private static String stripSlash(String value) {
        return value.endsWith("/") ? value.substring(0, value.length() - 1) : value;
    }

    public boolean configured() {
        return url != null && !url.isBlank() && apiKey != null && !apiKey.isBlank()
                && apiSecret != null && !apiSecret.isBlank();
    }
}
