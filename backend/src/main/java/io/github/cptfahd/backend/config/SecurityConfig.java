package io.github.cptfahd.backend.config;

import io.github.cptfahd.backend.auth.AccessTokenAuthenticator;
import io.github.cptfahd.backend.auth.JwtAuthenticationFilter;
import io.github.cptfahd.backend.ratelimit.RateLimitFilter;
import io.github.cptfahd.backend.ratelimit.RateLimiter;
import io.github.cptfahd.backend.voice.LiveKitWebhookController;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Configuration;
import org.springframework.http.HttpMethod;
import org.springframework.http.HttpStatus;
import org.springframework.security.authentication.AuthenticationManager;
import org.springframework.security.authentication.ProviderManager;
import org.springframework.security.authentication.dao.DaoAuthenticationProvider;
import org.springframework.security.config.Customizer;
import org.springframework.security.config.annotation.web.builders.HttpSecurity;
import org.springframework.security.config.annotation.web.configuration.EnableWebSecurity;
import org.springframework.security.config.annotation.web.configurers.AbstractHttpConfigurer;
import org.springframework.security.config.http.SessionCreationPolicy;
import org.springframework.security.core.userdetails.UserDetailsService;
import org.springframework.security.crypto.bcrypt.BCryptPasswordEncoder;
import org.springframework.security.crypto.password.PasswordEncoder;
import org.springframework.security.web.SecurityFilterChain;
import org.springframework.security.web.authentication.HttpStatusEntryPoint;
import org.springframework.security.web.authentication.UsernamePasswordAuthenticationFilter;
import org.springframework.web.cors.CorsConfiguration;
import org.springframework.web.cors.CorsConfigurationSource;
import org.springframework.web.cors.UrlBasedCorsConfigurationSource;

import java.util.List;

@Configuration
@EnableWebSecurity
public class SecurityConfig {

    @Bean
    public SecurityFilterChain securityFilterChain(HttpSecurity http, AccessTokenAuthenticator authenticator,
                                                   RateLimiter rateLimiter) throws Exception {
        // Stateless sessions (token-based authentication)
        // Disable CSRF (cross site request forgery): we use Bearer headers, not cookies
        http
                .sessionManagement(c -> c.sessionCreationPolicy(SessionCreationPolicy.STATELESS))
                .csrf(AbstractHttpConfigurer::disable)
                .cors(Customizer.withDefaults()) // picks up the corsConfigurationSource bean below
                .httpBasic(AbstractHttpConfigurer::disable)
                .formLogin(AbstractHttpConfigurer::disable)
                .authorizeHttpRequests(c -> c
                        .requestMatchers(HttpMethod.OPTIONS, "/**").permitAll() // CORS preflight
                        // login, register, refresh, logout, password reset; logout and refresh are proven
                        // by the refresh token in the body
                        .requestMatchers("/api/v1/auth/**").permitAll()
                        .requestMatchers("/error").permitAll()
                        // WebSocket handshake; the STOMP CONNECT frame carries the token (StompAuthInterceptor)
                        .requestMatchers("/ws").permitAll()
                        // LiveKit's webhooks carry LiveKit's signature, checked in the controller, not a user token
                        .requestMatchers(HttpMethod.POST, LiveKitWebhookController.PATH).permitAll()
                        .anyRequest().authenticated()
                )
                // Missing/invalid credentials -> clean 401 (default would be 403)
                .exceptionHandling(c -> c
                        .authenticationEntryPoint(new HttpStatusEntryPoint(HttpStatus.UNAUTHORIZED))
                )
                // Bearer token -> SecurityContext, before Spring's own username/password handling
                .addFilterBefore(new JwtAuthenticationFilter(authenticator),
                        UsernamePasswordAuthenticationFilter.class)
                // Per-IP limits first, so floods are turned away before any token or database work
                .addFilterBefore(new RateLimitFilter(rateLimiter), JwtAuthenticationFilter.class);
        return http.build();
    }

    /**
     * Used by the login endpoint. DaoAuthenticationProvider loads the user by email, checks the
     * BCrypt hash, and still runs a hash for unknown emails so response timing doesn't leak which
     * accounts exist.
     */
    @Bean
    public AuthenticationManager authenticationManager(UserDetailsService userDetailsService,
                                                       PasswordEncoder passwordEncoder) {
        DaoAuthenticationProvider provider = new DaoAuthenticationProvider(userDetailsService);
        provider.setPasswordEncoder(passwordEncoder);
        return new ProviderManager(provider);
    }

    @Bean
    public CorsConfigurationSource corsConfigurationSource(
            @Value("${app.cors.allowed-origins:}") List<String> allowedOrigins) {
        CorsConfiguration config = new CorsConfiguration();
        config.setAllowedOrigins(allowedOrigins.stream().filter(o -> !o.isBlank()).toList());
        config.setAllowedMethods(List.of("GET", "POST", "PUT", "PATCH", "DELETE", "OPTIONS"));
        config.setAllowedHeaders(List.of("Authorization", "Content-Type"));
        config.setMaxAge(3600L);

        UrlBasedCorsConfigurationSource source = new UrlBasedCorsConfigurationSource();
        source.registerCorsConfiguration("/api/**", config);
        return source;
    }

    @Bean
    public PasswordEncoder passwordEncoder() {
        return new BCryptPasswordEncoder();
    }
}
