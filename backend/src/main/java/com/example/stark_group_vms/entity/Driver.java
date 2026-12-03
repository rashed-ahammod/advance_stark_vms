package com.example.stark_group_vms.entity;

import com.example.stark_group_vms.enums.DriverStatus;
import jakarta.persistence.*;
import jakarta.validation.constraints.Email;
import jakarta.validation.constraints.NotBlank;
import lombok.AccessLevel;
import lombok.Getter;
import lombok.NoArgsConstructor;
import lombok.Setter;
import org.hibernate.annotations.CreationTimestamp;
import org.hibernate.annotations.UpdateTimestamp;

import java.time.LocalDate;
import java.time.LocalDateTime;

@Getter
@Setter
@NoArgsConstructor
@Entity
@Table(name = "drivers")
public class Driver {

    @Id
    @GeneratedValue(strategy = GenerationType.IDENTITY)
    private Long id;

    @NotBlank(message = "Driver name is required")
    @Column(nullable = false)
    private String fullName;

    @NotBlank(message = "Phone number is required")
    @Column(nullable = false, unique = true)
    private String phone;

    @NotBlank(message = "Licence number is required")
    @Column(nullable = false, unique = true)
    private String licenceNumber;

    private LocalDate licenceExpiryDate;

    private String nationalId;

    private LocalDate dateOfBirth;

    @Email(message = "Email must be a valid address")
    private String email;

    private String address;

    private LocalDate joiningDate;

    /** Null until the service defaults it on create; see {@code Vehicle.status}. */
    @Enumerated(EnumType.STRING)
    @Column(nullable = false)
    private DriverStatus status;

    @Setter(AccessLevel.NONE)
    @CreationTimestamp
    @Column(updatable = false)
    private LocalDateTime createdAt;

    @Setter(AccessLevel.NONE)
    @UpdateTimestamp
    private LocalDateTime updatedAt;
}
