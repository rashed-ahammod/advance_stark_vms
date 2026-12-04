package com.example.stark_group_vms.entity;

import com.example.stark_group_vms.enums.MaintenanceType;
import jakarta.persistence.*;
import jakarta.validation.constraints.NotNull;
import jakarta.validation.constraints.PositiveOrZero;
import lombok.AccessLevel;
import lombok.Getter;
import lombok.NoArgsConstructor;
import lombok.Setter;
import org.hibernate.annotations.CreationTimestamp;
import org.hibernate.annotations.UpdateTimestamp;

import java.math.BigDecimal;
import java.time.LocalDate;
import java.time.LocalDateTime;

/**
 * One piece of work done on a vehicle. Records are never overwritten by a later
 * service, so the rows for a vehicle are its maintenance history.
 */
@Getter
@Setter
@NoArgsConstructor
@Entity
@Table(name = "maintenance_records")
public class MaintenanceRecord {

    @Id
    @GeneratedValue(strategy = GenerationType.IDENTITY)
    private Long id;

    @ManyToOne(fetch = FetchType.LAZY, optional = false)
    @JoinColumn(name = "vehicle_id", nullable = false)
    private Vehicle vehicle;

    @NotNull(message = "Service date is required")
    @Column(nullable = false)
    private LocalDate serviceDate;

    @NotNull(message = "Maintenance type is required")
    @Enumerated(EnumType.STRING)
    @Column(nullable = false)
    private MaintenanceType maintenanceType;

    /** Kept exact; money must never go through a binary floating point type. */
    @PositiveOrZero(message = "Cost must not be negative")
    @Column(precision = 12, scale = 2)
    private BigDecimal cost;

    private String workshopName;

    private String workshopContact;

    @PositiveOrZero(message = "Odometer reading must not be negative")
    private Integer odometerReading;

    /** When this work is due again, if it recurs. */
    private LocalDate nextServiceDate;

    @Column(length = 1000)
    private String notes;

    @Setter(AccessLevel.NONE)
    @CreationTimestamp
    @Column(updatable = false)
    private LocalDateTime createdAt;

    @Setter(AccessLevel.NONE)
    @UpdateTimestamp
    private LocalDateTime updatedAt;
}
