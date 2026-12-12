package io.github.cptfahd.backend.users;

import io.github.cptfahd.backend.auth.AuthService;
import io.github.cptfahd.backend.auth.AuthUser;
import io.github.cptfahd.backend.auth.UserRepository;
import io.github.cptfahd.backend.auth.dto.ChangePasswordRequest;
import io.github.cptfahd.backend.auth.dto.UserResponse;
import jakarta.validation.Valid;
import lombok.RequiredArgsConstructor;
import org.springframework.http.HttpStatus;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.web.bind.annotation.*;
import org.springframework.web.server.ResponseStatusException;

@RestController
@RequestMapping("/api/v1/users")
@RequiredArgsConstructor
public class UserController {

    private final UserRepository userRepository;
    private final AuthService authService;

    /** The current user's profile. Lets the client validate a stored token at startup. */
    @GetMapping("/me")
    public UserResponse me(@AuthenticationPrincipal AuthUser principal) {
        return userRepository.findById(principal.id())
                .map(UserResponse::from)
                .orElseThrow(() -> new ResponseStatusException(HttpStatus.UNAUTHORIZED));
    }

    /** Needs the current password; signs out every other device. */
    @PutMapping("/me/password")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    public void changePassword(@AuthenticationPrincipal AuthUser principal,
                               @Valid @RequestBody ChangePasswordRequest request) {
        authService.changePassword(principal, request);
    }
}
