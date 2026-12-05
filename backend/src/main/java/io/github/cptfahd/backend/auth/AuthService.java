package io.github.cptfahd.backend.auth;

import io.github.cptfahd.backend.auth.dto.AuthResponse;
import io.github.cptfahd.backend.auth.dto.LoginRequest;
import io.github.cptfahd.backend.auth.dto.RegisterRequest;
import io.github.cptfahd.backend.auth.dto.UserResponse;
import lombok.RequiredArgsConstructor;
import org.springframework.security.authentication.AuthenticationManager;
import org.springframework.security.authentication.UsernamePasswordAuthenticationToken;
import org.springframework.security.core.AuthenticationException;
import org.springframework.security.crypto.password.PasswordEncoder;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.util.Locale;

@Service
@RequiredArgsConstructor
public class AuthService {

    private final UserRepository userRepository;
    private final PasswordEncoder passwordEncoder;
    private final AuthenticationManager authenticationManager;
    private final JwtService jwtService;

    @Transactional
    public UserResponse register(RegisterRequest request) {
        // User lowercases these on persist, so compare in lowercase too.
        String username = request.username().trim().toLowerCase(Locale.ROOT);
        String email = request.email().trim().toLowerCase(Locale.ROOT);

        if (userRepository.existsByUsername(username)) {
            throw new DuplicateFieldException("username", "is already taken");
        }
        if (userRepository.existsByEmail(email)) {
            throw new DuplicateFieldException("email", "is already registered");
        }

        String displayName = request.displayName() == null || request.displayName().isBlank()
                ? request.username().trim()
                : request.displayName().trim();

        User user = User.builder()
                .username(username)
                .displayName(displayName)
                .email(email)
                .passwordHash(passwordEncoder.encode(request.password()))
                .build();

        return UserResponse.from(userRepository.saveAndFlush(user));
    }

    /**
     * Verifies email + password through Spring's AuthenticationManager and issues a JWT.
     *
     * @throws AuthenticationException for an unknown email or a wrong password alike
     *                                 (handled as one 401, so accounts can't be enumerated)
     */
    public AuthResponse login(LoginRequest request) {
        var authentication = authenticationManager.authenticate(
                UsernamePasswordAuthenticationToken.unauthenticated(request.email(), request.password()));
        AuthUser user = (AuthUser) authentication.getPrincipal();
        return AuthResponse.of(jwtService.generateToken(user.id()), user);
    }
}
