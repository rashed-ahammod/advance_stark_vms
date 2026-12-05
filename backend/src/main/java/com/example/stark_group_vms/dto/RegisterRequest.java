package com.example.stark_group_vms.dto;

import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.Pattern;
import jakarta.validation.constraints.Size;

/**
 * What somebody has to supply to open an account.
 *
 * <p>The limits here are the ones the client cannot discover for itself. The
 * password's upper bound is the interesting one: BCrypt hashes at most 72
 * bytes and discards the rest without complaint, so accepting a longer one
 * would leave the account weaker than the person who typed it believes. It is
 * refused rather than truncated.
 */
public record RegisterRequest(
        @NotBlank(message = "Username is required")
        @Size(min = 3, max = 50, message = "Username must be between 3 and 50 characters")
        @Pattern(
                regexp = "^[A-Za-z0-9._-]+$",
                message = "Username may contain only letters, digits, dots, underscores and hyphens")
        String username,

        @NotBlank(message = "Password is required")
        @Size(min = 8, max = 72, message = "Password must be between 8 and 72 characters")
        String password,

        @NotBlank(message = "Full name is required")
        @Size(max = 100, message = "Full name must be at most 100 characters")
        String fullName
) {
}
