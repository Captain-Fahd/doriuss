package io.github.cptfahd.backend.auth;

import io.github.cptfahd.backend.auth.dto.AuthResponse;
import io.github.cptfahd.backend.auth.dto.LoginRequest;
import io.github.cptfahd.backend.auth.dto.PasswordResetConfirmRequest;
import io.github.cptfahd.backend.auth.dto.PasswordResetRequest;
import io.github.cptfahd.backend.auth.dto.RefreshRequest;
import io.github.cptfahd.backend.auth.dto.RegisterRequest;
import io.github.cptfahd.backend.auth.dto.TokenResponse;
import io.github.cptfahd.backend.auth.dto.UserResponse;
import jakarta.servlet.http.HttpServletRequest;
import jakarta.validation.Valid;
import lombok.RequiredArgsConstructor;
import org.springframework.http.HttpStatus;
import org.springframework.web.bind.annotation.*;

@RestController
@RequestMapping("/api/v1/auth")
@RequiredArgsConstructor
public class AuthController {

    private final AuthService authService;
    private final SessionService sessionService;
    private final PasswordResetService passwordResetService;

    @PostMapping("/register")
    @ResponseStatus(HttpStatus.CREATED)
    public UserResponse register(@Valid @RequestBody RegisterRequest request) {
        return authService.register(request);
    }

    /** The client's address is the proxy's unless forwarded headers are trusted (see application-prod). */
    @PostMapping("/login")
    public AuthResponse login(@Valid @RequestBody LoginRequest request, HttpServletRequest http) {
        return authService.login(request, http.getRemoteAddr());
    }

    /** Swaps the refresh token for a new pair. Public: the access token may already have expired. */
    @PostMapping("/refresh")
    public TokenResponse refresh(@Valid @RequestBody RefreshRequest request, HttpServletRequest http) {
        return sessionService.refresh(request.refreshToken(), http.getRemoteAddr());
    }

    /** Ends this device's session. Public for the same reason as refresh; the refresh token proves the device. */
    @PostMapping("/logout")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    public void logout(@Valid @RequestBody RefreshRequest request) {
        sessionService.logout(request.refreshToken());
    }

    /** Emails a reset code if the address has an account. Always 202, so it can't reveal which do. */
    @PostMapping("/password-reset")
    @ResponseStatus(HttpStatus.ACCEPTED)
    public void requestPasswordReset(@Valid @RequestBody PasswordResetRequest request) {
        passwordResetService.request(request.email());
    }

    /** Sets a new password with the emailed code; every device is signed out. */
    @PostMapping("/password-reset/confirm")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    public void confirmPasswordReset(@Valid @RequestBody PasswordResetConfirmRequest request) {
        passwordResetService.confirm(request.code(), request.newPassword());
    }
}
