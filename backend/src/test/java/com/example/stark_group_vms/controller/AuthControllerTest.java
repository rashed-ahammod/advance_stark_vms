package com.example.stark_group_vms.controller;

import com.example.stark_group_vms.dto.LoginRequest;
import com.example.stark_group_vms.dto.LoginResponse;
import com.example.stark_group_vms.dto.RegisterRequest;
import com.example.stark_group_vms.dto.UserResponse;
import com.example.stark_group_vms.exception.GlobalExceptionHandler;
import com.example.stark_group_vms.exception.DuplicateResourceException;
import com.example.stark_group_vms.exception.InvalidCredentialsException;
import com.example.stark_group_vms.service.AuthService;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.http.MediaType;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.setup.MockMvcBuilders;

import static org.mockito.ArgumentMatchers.any;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.never;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

class AuthControllerTest {

    private MockMvc mockMvc;
    private AuthService authService;

    @BeforeEach
    void setUp() {
        authService = mock(AuthService.class);
        AuthController controller = new AuthController(authService);
        mockMvc = MockMvcBuilders.standaloneSetup(controller)
                .setControllerAdvice(new GlobalExceptionHandler())
                .build();
    }

    @Test
    void login_validCredentials_returnsToken() throws Exception {
        LoginResponse response = LoginResponse.of(
                "header.payload.signature", 86400, new UserResponse(1L, "admin", "Administrator"));
        when(authService.login(any(LoginRequest.class))).thenReturn(response);

        mockMvc.perform(post("/api/auth/login")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("""
                                { "username": "admin", "password": "secret" }
                                """))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.token").value("header.payload.signature"))
                .andExpect(jsonPath("$.tokenType").value("Bearer"))
                .andExpect(jsonPath("$.expiresIn").value(86400))
                .andExpect(jsonPath("$.user.username").value("admin"));
    }

    @Test
    void login_wrongPassword_returns401() throws Exception {
        when(authService.login(any(LoginRequest.class)))
                .thenThrow(new InvalidCredentialsException("Invalid username or password"));

        mockMvc.perform(post("/api/auth/login")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("""
                                { "username": "admin", "password": "wrong" }
                                """))
                .andExpect(status().isUnauthorized())
                .andExpect(jsonPath("$.status").value(401))
                .andExpect(jsonPath("$.message").value("Invalid username or password"));
    }

    @Test
    void login_blankFields_returns400WithFieldErrors() throws Exception {
        mockMvc.perform(post("/api/auth/login")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("""
                                { "username": "", "password": "" }
                                """))
                .andExpect(status().isBadRequest())
                .andExpect(jsonPath("$.status").value(400))
                .andExpect(jsonPath("$.errors.username").value("Username is required"))
                .andExpect(jsonPath("$.errors.password").value("Password is required"));
    }

    @Test
    void login_neverEchoesPassword() throws Exception {
        when(authService.login(any(LoginRequest.class)))
                .thenThrow(new InvalidCredentialsException("Invalid username or password"));

        String body = mockMvc.perform(post("/api/auth/login")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("""
                                { "username": "admin", "password": "sup3rs3cret" }
                                """))
                .andExpect(status().isUnauthorized())
                .andReturn().getResponse().getContentAsString();

        org.junit.jupiter.api.Assertions.assertFalse(
                body.contains("sup3rs3cret"), "error response must not echo the password");
    }

    private static String registration(String username, String password, String fullName) {
        return """
                { "username": "%s", "password": "%s", "fullName": "%s" }
                """.formatted(username, password, fullName);
    }

    @Test
    void register_validDetails_returns201AndSignsIn() throws Exception {
        LoginResponse response = LoginResponse.of(
                "header.payload.signature", 86400, new UserResponse(7L, "rahim", "Rahim Uddin"));
        when(authService.register(any(RegisterRequest.class))).thenReturn(response);

        mockMvc.perform(post("/api/auth/register")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(registration("rahim", "a-good-password", "Rahim Uddin")))
                .andExpect(status().isCreated())
                .andExpect(jsonPath("$.token").value("header.payload.signature"))
                .andExpect(jsonPath("$.tokenType").value("Bearer"))
                .andExpect(jsonPath("$.user.id").value(7))
                .andExpect(jsonPath("$.user.username").value("rahim"))
                // Whatever else the body carries, it never carries the password.
                .andExpect(jsonPath("$.user.password").doesNotExist())
                .andExpect(jsonPath("$.password").doesNotExist());
    }

    @Test
    void register_usernameTaken_returns409() throws Exception {
        when(authService.register(any(RegisterRequest.class)))
                .thenThrow(new DuplicateResourceException("Username 'rahim' is already taken"));

        mockMvc.perform(post("/api/auth/register")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(registration("rahim", "a-good-password", "Rahim Uddin")))
                .andExpect(status().isConflict())
                .andExpect(jsonPath("$.message").value("Username 'rahim' is already taken"));
    }

    @Test
    void register_shortPassword_isRefusedBeforeTheServiceIsCalled() throws Exception {
        mockMvc.perform(post("/api/auth/register")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(registration("rahim", "short", "Rahim Uddin")))
                .andExpect(status().isBadRequest())
                .andExpect(jsonPath("$.errors.password")
                        .value("Password must be between 8 and 72 characters"));

        verify(authService, never()).register(any(RegisterRequest.class));
    }

    @Test
    void register_passwordLongerThanBcryptReads_isRefusedRatherThanTruncated() throws Exception {
        // BCrypt hashes at most 72 bytes and discards the rest in silence, so a
        // longer password would leave the account weaker than the person who
        // typed it believes.
        String tooLong = "p".repeat(73);

        mockMvc.perform(post("/api/auth/register")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(registration("rahim", tooLong, "Rahim Uddin")))
                .andExpect(status().isBadRequest())
                .andExpect(jsonPath("$.errors.password").exists());

        verify(authService, never()).register(any(RegisterRequest.class));
    }

    @Test
    void register_exactlySeventyTwoCharacters_isAccepted() throws Exception {
        LoginResponse response = LoginResponse.of(
                "header.payload.signature", 86400, new UserResponse(7L, "rahim", "Rahim Uddin"));
        when(authService.register(any(RegisterRequest.class))).thenReturn(response);

        mockMvc.perform(post("/api/auth/register")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(registration("rahim", "p".repeat(72), "Rahim Uddin")))
                .andExpect(status().isCreated());
    }

    @Test
    void register_usernameWithASpace_isRefused() throws Exception {
        mockMvc.perform(post("/api/auth/register")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(registration("rahim uddin", "a-good-password", "Rahim Uddin")))
                .andExpect(status().isBadRequest())
                .andExpect(jsonPath("$.errors.username").exists());
    }

    @Test
    void register_everythingBlank_namesEveryFieldAtOnce() throws Exception {
        // One round trip, not three: the form shows every problem together.
        mockMvc.perform(post("/api/auth/register")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(registration("", "", "")))
                .andExpect(status().isBadRequest())
                .andExpect(jsonPath("$.errors.username").exists())
                .andExpect(jsonPath("$.errors.password").exists())
                .andExpect(jsonPath("$.errors.fullName").exists());
    }
}
