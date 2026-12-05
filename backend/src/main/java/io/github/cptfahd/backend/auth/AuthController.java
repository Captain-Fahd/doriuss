package io.github.cptfahd.backend.auth;

import io.github.cptfahd.backend.auth.dto.AuthResponse;
import io.github.cptfahd.backend.auth.dto.LoginRequest;
import io.github.cptfahd.backend.auth.dto.RegisterRequest;
import io.github.cptfahd.backend.auth.dto.UserResponse;
import jakarta.validation.Valid;
import lombok.RequiredArgsConstructor;
import org.springframework.http.HttpStatus;
import org.springframework.web.bind.annotation.*;

@RestController
@RequestMapping("/api/v1/auth")
@RequiredArgsConstructor
public class AuthController {

    private final AuthService authService;

    @PostMapping("/register")
    @ResponseStatus(HttpStatus.CREATED)
    public UserResponse register(@Valid @RequestBody RegisterRequest request) {
        return authService.register(request);
    }

    @PostMapping("/login")
    public AuthResponse login(@Valid @RequestBody LoginRequest request) {
        return authService.login(request);
    }
}
