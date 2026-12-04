package com.example.stark_group_vms.dto;

import com.example.stark_group_vms.entity.DriverAssignment;

import java.time.Duration;
import java.time.LocalDateTime;

/**
 * One spell of a driver holding a vehicle. {@code active} is true for the spell
 * still running, and {@code days} counts from the start to the release - or to now
 * while it is still open, so a client can show "driving for 12 days" without doing
 * the arithmetic itself.
 */
public record DriverAssignmentResponse(
        Long id,
        Long vehicleId,
        String vehicleNumber,
        Long driverId,
        String driverName,
        LocalDateTime assignedAt,
        LocalDateTime releasedAt,
        boolean active,
        long days
) {
    /**
     * {@code now} is passed in rather than read here, so every row in one response
     * is measured against the same moment.
     *
     * <p>{@code driverId} is null once the driver record has been deleted;
     * {@code driverName} is the name recorded at the time and is always present.
     */
    public static DriverAssignmentResponse from(DriverAssignment assignment, LocalDateTime now) {
        LocalDateTime until = assignment.getReleasedAt() == null
                ? now
                : assignment.getReleasedAt();
        return new DriverAssignmentResponse(
                assignment.getId(),
                assignment.getVehicle().getId(),
                assignment.getVehicle().getVehicleNumber(),
                // Reading only the id of a lazy reference does not load the row.
                assignment.getDriver() == null ? null : assignment.getDriver().getId(),
                assignment.getDriverName(),
                assignment.getAssignedAt(),
                assignment.getReleasedAt(),
                assignment.getReleasedAt() == null,
                Duration.between(assignment.getAssignedAt(), until).toDays()
        );
    }
}
