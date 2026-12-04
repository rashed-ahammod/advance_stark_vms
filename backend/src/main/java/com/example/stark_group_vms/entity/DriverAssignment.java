package com.example.stark_group_vms.entity;

import jakarta.persistence.*;
import lombok.AccessLevel;
import lombok.Getter;
import lombok.NoArgsConstructor;
import lombok.Setter;
import org.hibernate.annotations.CreationTimestamp;

import java.time.LocalDateTime;

/**
 * One spell of a driver holding a vehicle: when it began, and when it ended.
 * {@code releasedAt} null means it is the current assignment.
 *
 * <p>Written only as a consequence of assigning and releasing a driver, and never
 * edited afterwards. A record that can be rewritten is not a record, and the whole
 * value of this table is that it can be trusted when someone asks who was driving
 * on the day of an accident or a fine.
 */
@Getter
@Setter
@NoArgsConstructor
@Entity
@Table(name = "driver_assignments")
public class DriverAssignment {

    @Id
    @GeneratedValue(strategy = GenerationType.IDENTITY)
    private Long id;

    @ManyToOne(fetch = FetchType.LAZY, optional = false)
    @JoinColumn(name = "vehicle_id", nullable = false)
    private Vehicle vehicle;

    /**
     * Nullable on purpose: deleting a driver clears this and keeps the row. The
     * alternative is losing the history, or never letting a driver who has held a
     * vehicle be deleted - and neither is acceptable.
     */
    @ManyToOne(fetch = FetchType.LAZY)
    @JoinColumn(name = "driver_id")
    private Driver driver;

    /**
     * The driver's name as it was at the time. Kept so a spell stays readable after
     * the driver record is gone, and so renaming a driver does not quietly rewrite
     * what the history says about a spell years ago.
     */
    @Column(nullable = false)
    private String driverName;

    @Setter(AccessLevel.NONE)
    @CreationTimestamp
    @Column(nullable = false, updatable = false)
    private LocalDateTime assignedAt;

    /** Null while the driver still holds the vehicle. */
    private LocalDateTime releasedAt;
}
