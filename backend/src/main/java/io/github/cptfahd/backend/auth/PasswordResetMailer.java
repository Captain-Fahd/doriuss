package io.github.cptfahd.backend.auth;

import org.springframework.beans.factory.annotation.Value;
import org.springframework.mail.SimpleMailMessage;
import org.springframework.mail.javamail.JavaMailSender;
import org.springframework.stereotype.Component;

import java.time.Duration;

/** Sends the reset code by email (SMTP, from {@code spring.mail.*}). */
@Component
public class PasswordResetMailer {

    private final JavaMailSender mail;
    private final String from;

    public PasswordResetMailer(JavaMailSender mail, @Value("${app.mail.from:}") String from) {
        this.mail = mail;
        this.from = from;
    }

    public void send(String to, String displayName, String code, Duration validFor) {
        SimpleMailMessage message = new SimpleMailMessage();
        if (!from.isBlank()) message.setFrom(from);
        message.setTo(to);
        message.setSubject("Your Doriuss password reset code");
        message.setText("""
                Hi %s,

                Someone (hopefully you) asked to reset the password of your Doriuss account. Your code is:

                    %s

                Enter it in the app within %d minutes. It works once.

                If you didn't ask for this, you can ignore this email: your password hasn't changed.
                """.formatted(displayName, code, validFor.toMinutes()));
        mail.send(message);
    }
}
