package com.example.stark_group_vms.entity;

import com.example.stark_group_vms.enums.FuelType;
import com.example.stark_group_vms.enums.VehicleStatus;
import com.example.stark_group_vms.enums.VehicleType;
import jakarta.persistence.*;
import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.NotNull;
import jakarta.validation.constraints.PositiveOrZero;
import lombok.AccessLevel;
import lombok.Getter;
import lombok.NoArgsConstructor;
import lombok.Setter;
import org.hibernate.annotations.CreationTimestamp;
import org.hibernate.annotations.UpdateTimestamp;

import java.time.LocalDateTime;

@Getter
@Setter
@NoArgsConstructor
@Entity
@Table(name = "vehicles")
public class Vehicle {

    @Id
    @GeneratedValue(strategy = GenerationType.IDENTITY)
    private Long id;

    @NotBlank(message = "Vehicle number is required")
    @Column(nullable = false, unique = true)
    private String vehicleNumber;

    @NotNull(message = "Vehicle type is required")
    @Enumerated(EnumType.STRING)
    @Column(nullable = false)
    private VehicleType vehicleType;

    @NotBlank(message = "Brand is required")
    @Column(nullable = false)
    private String brand;

    @NotBlank(message = "Model is required")
    @Column(nullable = false)
    private String model;

    private Integer manufacturingYear;

    private String color;

    @Enumerated(EnumType.STRING)
    private FuelType fuelType;

    private Integer seatingCapacity;

    /**
     * How far the vehicle has run, in kilometres. Null until a reading is recorded.
     *
     * <p>Stored rather than derived from the maintenance records: a reading can be
     * taken any day, not only when the vehicle visits a workshop, and a fleet with
     * no service history yet still has vehicles that have covered distance.
     * Recording a service does keep it up to date - see {@code MaintenanceService}.
     */
    @PositiveOrZero(message = "Odometer reading must not be negative")
    private Integer currentOdometer;

    /**
     * The driver currently assigned to this vehicle, or null when nobody is.
     * Assignment is changed only through the dedicated endpoints, never by a
     * plain vehicle update.
     */
    @ManyToOne(fetch = FetchType.LAZY)
    @JoinColumn(name = "driver_id")
    private Driver driver;

    /**
     * Kept in step with the assigned driver so existing clients that read the
     * flat contact fields keep working. Free text while no driver is assigned.
     */
    private String driverName;

    private String driverPhone;

    /**
     * Left null rather than defaulted here: a field initialiser would make an
     * omitted status in a request body indistinguishable from an explicit one, and
     * a plain update would then silently reset the vehicle to AVAILABLE. The
     * service fills the default in on create and keeps the stored value on update.
     */
    @Enumerated(EnumType.STRING)
    @Column(nullable = false)
    private VehicleStatus status;

    /**
     * When the photo was last uploaded, or null when there is none. The bytes live
     * in a table of their own; this column is here so a list can say whether a
     * photo exists without reading one, and so a client can bust its own cache
     * after a replacement by appending the value to the photo URL.
     *
     * <p>Written only by the photo endpoints, never by a create or update body.
     */
    private LocalDateTime photoUpdatedAt;

    @Setter(AccessLevel.NONE)
    @CreationTimestamp
    @Column(updatable = false)
    private LocalDateTime createdAt;

    @Setter(AccessLevel.NONE)
    @UpdateTimestamp
    private LocalDateTime updatedAt;
}
