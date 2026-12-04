package com.marco.bankapp.auth.service;

import com.marco.bankapp.auth.dto.request.RegisterRequest;
import com.marco.bankapp.auth.dto.response.RegisterResponse;
import com.marco.bankapp.auth.entity.AppUser;
import com.marco.bankapp.auth.enums.Role;
import com.marco.bankapp.auth.enums.UserStatus;
import com.marco.bankapp.auth.mapper.AuthMapper;
import com.marco.bankapp.auth.repository.AppUserRepository;
import com.marco.bankapp.common.exception.ConflictException;
import com.marco.bankapp.customer.service.CustomerService;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.extension.ExtendWith;
import org.mockito.ArgumentCaptor;
import org.mockito.Mock;
import org.mockito.junit.jupiter.MockitoExtension;
import org.springframework.dao.DataIntegrityViolationException;
import org.springframework.security.crypto.password.PasswordEncoder;

import java.time.LocalDate;
import java.util.Set;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertThrows;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.never;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.verifyNoInteractions;
import static org.mockito.Mockito.when;

@ExtendWith(MockitoExtension.class)
class AuthServiceTest {

    @Mock
    private AppUserRepository appUserRepository;

    @Mock
    private PasswordEncoder passwordEncoder;

    @Mock
    private CustomerService customerService;

    private AuthService authService;

    @BeforeEach
    void setUp() {
        authService = new AuthService(
                appUserRepository,
                passwordEncoder,
                customerService,
                new AuthMapper()
        );
    }

    @Test
    void register_shouldSaveUserWithLowercaseEmailAndCreateCustomer() {
        RegisterRequest request = registerRequest("  Marco.Manrique@Example.COM ");

        when(appUserRepository.existsByEmail("marco.manrique@example.com"))
                .thenReturn(false);
        when(passwordEncoder.encode("Secreta123"))
                .thenReturn("hashed-password");
        when(appUserRepository.saveAndFlush(any(AppUser.class)))
                .thenAnswer(invocation -> invocation.getArgument(0));

        RegisterResponse response = authService.register(request);

        ArgumentCaptor<AppUser> savedUser = ArgumentCaptor.forClass(AppUser.class);
        verify(appUserRepository).saveAndFlush(savedUser.capture());

        assertEquals("marco.manrique@example.com", savedUser.getValue().getEmail());
        assertEquals("hashed-password", savedUser.getValue().getPasswordHash());
        assertEquals("marco.manrique@example.com", response.getEmail());
        assertEquals(Set.of(Role.CLIENTE), response.getRoles());
        assertEquals(UserStatus.ACTIVE, response.getStatus());

        verify(customerService).createForRegistration(
                savedUser.getValue().getId(),
                "Marco",
                "Manrique",
                "7471234567",
                LocalDate.of(2002, 5, 14)
        );
    }

    @Test
    void register_shouldThrowConflictWhenEmailAlreadyExists() {
        RegisterRequest request = mock(RegisterRequest.class);
        when(request.getEmail()).thenReturn("marco@example.com");

        when(appUserRepository.existsByEmail("marco@example.com"))
                .thenReturn(true);

        ConflictException exception = assertThrows(
                ConflictException.class,
                () -> authService.register(request)
        );

        assertEquals("EMAIL_ALREADY_EXISTS", exception.getCode());
        verify(appUserRepository, never()).saveAndFlush(any(AppUser.class));
        verifyNoInteractions(customerService);
    }

    @Test
    void register_shouldThrowConflictWhenDatabaseRejectsDuplicateEmail() {
        RegisterRequest request = mock(RegisterRequest.class);
        when(request.getEmail()).thenReturn("marco@example.com");
        when(request.getPassword()).thenReturn("Secreta123");

        when(appUserRepository.existsByEmail("marco@example.com"))
                .thenReturn(false);
        when(passwordEncoder.encode("Secreta123"))
                .thenReturn("hashed-password");
        when(appUserRepository.saveAndFlush(any(AppUser.class)))
                .thenThrow(new DataIntegrityViolationException("uq_app_users_email"));

        ConflictException exception = assertThrows(
                ConflictException.class,
                () -> authService.register(request)
        );

        assertEquals("EMAIL_ALREADY_EXISTS", exception.getCode());
        verifyNoInteractions(customerService);
    }

    private RegisterRequest registerRequest(String email) {
        RegisterRequest request = mock(RegisterRequest.class);
        when(request.getEmail()).thenReturn(email);
        when(request.getPassword()).thenReturn("Secreta123");
        when(request.getFirstName()).thenReturn("Marco");
        when(request.getLastName()).thenReturn("Manrique");
        when(request.getPhone()).thenReturn("7471234567");
        when(request.getDateOfBirth()).thenReturn(LocalDate.of(2002, 5, 14));
        return request;
    }

}
