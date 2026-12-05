package com.example.stark_group_vms.service;

import com.example.stark_group_vms.dto.LoginResponse;
import com.example.stark_group_vms.dto.RegisterRequest;
import com.example.stark_group_vms.entity.User;
import com.example.stark_group_vms.exception.DuplicateResourceException;
import com.example.stark_group_vms.repository.UserRepository;
import com.example.stark_group_vms.security.JwtService;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.mockito.ArgumentCaptor;
import org.springframework.dao.DataIntegrityViolationException;
import org.springframework.security.crypto.bcrypt.BCryptPasswordEncoder;
import org.springframework.security.crypto.password.PasswordEncoder;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertNotEquals;
import static org.junit.jupiter.api.Assertions.assertThrows;
import static org.junit.jupiter.api.Assertions.assertTrue;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.anyString;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;

class AuthServiceTest {

    private UserRepository userRepository;
    private JwtService jwtService;
    private AuthService authService;

    /** The real encoder, not a mock: what it does to the password is the point. */
    private final PasswordEncoder passwordEncoder = new BCryptPasswordEncoder();

    @BeforeEach
    void setUp() {
        userRepository = mock(UserRepository.class);
        jwtService = mock(JwtService.class);
        authService = new AuthService(userRepository, passwordEncoder, jwtService);

        when(userRepository.saveAndFlush(any(User.class))).thenAnswer(invocation -> {
            User saved = invocation.getArgument(0);
            saved.setId(7L);
            return saved;
        });
        when(jwtService.generateToken(any(User.class))).thenReturn("header.payload.signature");
        when(jwtService.getExpirySeconds()).thenReturn(86400L);
    }

    private static RegisterRequest request(String username, String password, String fullName) {
        return new RegisterRequest(username, password, fullName);
    }

    @Test
    void register_newUsername_signsTheAccountIn() {
        LoginResponse response = authService.register(
                request("rahim", "a-good-password", "Rahim Uddin"));

        // The account it just created is signed in, so the person is not asked
        // to type the password they typed a moment ago.
        assertEquals("header.payload.signature", response.token());
        assertEquals("Bearer", response.tokenType());
        assertEquals(86400L, response.expiresIn());
        assertEquals("rahim", response.user().username());
        assertEquals("Rahim Uddin", response.user().fullName());
        assertEquals(7L, response.user().id());
    }

    @Test
    void register_storesTheHashAndNotThePassword() {
        authService.register(request("rahim", "a-good-password", "Rahim Uddin"));

        ArgumentCaptor<User> stored = ArgumentCaptor.forClass(User.class);
        verify(userRepository).saveAndFlush(stored.capture());

        String saved = stored.getValue().getPassword();
        assertNotEquals("a-good-password", saved);
        assertTrue(saved.startsWith("$2"), "expected a BCrypt hash, got: " + saved);
        assertTrue(passwordEncoder.matches("a-good-password", saved));
    }

    @Test
    void register_trimsTheNameAndTheUsername() {
        authService.register(request("  rahim  ", "a-good-password", "  Rahim Uddin  "));

        ArgumentCaptor<User> stored = ArgumentCaptor.forClass(User.class);
        verify(userRepository).saveAndFlush(stored.capture());
        assertEquals("rahim", stored.getValue().getUsername());
        assertEquals("Rahim Uddin", stored.getValue().getFullName());
    }

    @Test
    void register_usernameAlreadyTaken_isRefused() {
        when(userRepository.existsByUsernameIgnoreCase("rahim")).thenReturn(true);

        DuplicateResourceException refused = assertThrows(DuplicateResourceException.class,
                () -> authService.register(request("rahim", "a-good-password", "Rahim Uddin")));

        assertEquals("Username 'rahim' is already taken", refused.getMessage());
        verify(userRepository, org.mockito.Mockito.never()).saveAndFlush(any(User.class));
    }

    @Test
    void register_differentlyCasedName_isTheSameName() {
        // Login looks a username up without regard to case, so two spellings of
        // one name would not be two accounts - it would be a lookup that fails
        // for both of them.
        when(userRepository.existsByUsernameIgnoreCase("RAHIM")).thenReturn(true);

        assertThrows(DuplicateResourceException.class,
                () -> authService.register(request("RAHIM", "a-good-password", "Rahim Uddin")));
    }

    @Test
    void register_checkedTheNameButLostTheRace_isStillRefused() {
        // Two requests for one name can both pass the check; the database index
        // is what actually decides, and the loser gets the answer the check
        // would have given a moment earlier.
        when(userRepository.existsByUsernameIgnoreCase(anyString())).thenReturn(false);
        when(userRepository.saveAndFlush(any(User.class)))
                .thenThrow(new DataIntegrityViolationException("ux_users_username_lower"));

        DuplicateResourceException refused = assertThrows(DuplicateResourceException.class,
                () -> authService.register(request("rahim", "a-good-password", "Rahim Uddin")));

        assertEquals("Username 'rahim' is already taken", refused.getMessage());
    }
}
