package io.github.cptfahd.backend.auth;

/**
 * A reset code was made for an existing account. The email goes out after the transaction commits, on
 * another thread, so the request takes about as long whether or not the address has an account.
 */
public record PasswordResetRequestedEvent(String email, String displayName, String code) {

    @Override
    public String toString() {
        return "PasswordResetRequestedEvent[code hidden]"; // keep codes out of logs
    }
}
