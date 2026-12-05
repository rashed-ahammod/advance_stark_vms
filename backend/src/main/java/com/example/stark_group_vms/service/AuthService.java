package com.example.stark_group_vms.service;

import com.example.stark_group_vms.dto.LoginRequest;
import com.example.stark_group_vms.dto.LoginResponse;
import com.example.stark_group_vms.dto.RegisterRequest;
import com.example.stark_group_vms.dto.UserResponse;
import com.example.stark_group_vms.entity.User;
import com.example.stark_group_vms.exception.DuplicateResourceException;
import com.example.stark_group_vms.exception.InvalidCredentialsException;
import com.example.stark_group_vms.exception.ResourceNotFoundException;
import com.example.stark_group_vms.repository.UserRepository;
import com.example.stark_group_vms.security.JwtService;
import org.springframework.dao.DataIntegrityViolationException;
import org.springframework.security.crypto.password.PasswordEncoder;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

@Service
public class AuthService {

    private final UserRepository userRepository;
    private final PasswordEncoder passwordEncoder;
    private final JwtService jwtService;

    public AuthService(UserRepository userRepository,
                       PasswordEncoder passwordEncoder,
                       JwtService jwtService) {
        this.userRepository = userRepository;
        this.passwordEncoder = passwordEncoder;
        this.jwtService = jwtService;
    }

    @Transactional(readOnly = true)
    public LoginResponse login(LoginRequest request) {
        // The same message is returned whether the username or the password is
        // wrong, so the response cannot be used to discover valid usernames.
        User user = userRepository.findByUsernameIgnoreCase(request.username().trim())
                .orElseThrow(() -> new InvalidCredentialsException("Invalid username or password"));

        if (!passwordEncoder.matches(request.password(), user.getPassword())) {
            throw new InvalidCredentialsException("Invalid username or password");
        }

        String token = jwtService.generateToken(user);
        return LoginResponse.of(token, jwtService.getExpirySeconds(), UserResponse.from(user));
    }

    /**
     * Opens an account and signs it in.
     *
     * <p>Answering with a token rather than with the new account alone: the
     * person has just typed a password, and asking them to type it again to
     * reach the screen they were already heading for is a step that exists
     * only because the server declined to take one.
     *
     * <p>Two spellings of one name are one name. Login looks a username up
     * without regard to case, so letting both "Admin" and "admin" exist would
     * not create two accounts - it would break the lookup for both of them.
     * The database holds a unique index on the lowered username, so two
     * requests racing for the same name end with one of them refused rather
     * than with a pair of rows that nobody can sign in to.
     */
    @Transactional
    public LoginResponse register(RegisterRequest request) {
        String username = request.username().trim();
        String fullName = request.fullName().trim();

        if (userRepository.existsByUsernameIgnoreCase(username)) {
            throw new DuplicateResourceException(
                    "Username '" + username + "' is already taken");
        }

        User user = new User();
        user.setUsername(username);
        // Hashed before it is stored, and never written anywhere else: the
        // request object is the only place the typed password exists.
        user.setPassword(passwordEncoder.encode(request.password()));
        user.setFullName(fullName);

        User saved;
        try {
            saved = userRepository.saveAndFlush(user);
        } catch (DataIntegrityViolationException raced) {
            // The check above lost a race with another request for the same
            // name. The index caught it, and the answer is the one the check
            // would have given a moment earlier.
            throw new DuplicateResourceException(
                    "Username '" + username + "' is already taken");
        }

        String token = jwtService.generateToken(saved);
        return LoginResponse.of(token, jwtService.getExpirySeconds(), UserResponse.from(saved));
    }

    @Transactional(readOnly = true)
    public UserResponse getByUsername(String username) {
        User user = userRepository.findByUsernameIgnoreCase(username)
                .orElseThrow(() -> new ResourceNotFoundException("User not found: " + username));
        return UserResponse.from(user);
    }
}
