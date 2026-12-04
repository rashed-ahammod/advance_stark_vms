package com.example.stark_group_vms.dto;

import com.example.stark_group_vms.entity.Driver;
import com.example.stark_group_vms.enums.DocumentExpiryStatus;
import com.example.stark_group_vms.enums.DriverStatus;

import java.time.LocalDate;
import java.time.LocalDateTime;
import java.time.temporal.ChronoUnit;

public record DriverResponse(
        Long id,
        String fullName,
        String phone,
        String licenceNumber,
        LocalDate licenceExpiryDate,
        DocumentExpiryStatus licenceExpiryStatus,
        Long daysUntilLicenceExpiry,
        String nationalId,
        LocalDate dateOfBirth,
        String email,
        String address,
        LocalDate joiningDate,
        boolean hasPhoto,
        LocalDateTime photoUpdatedAt,
        DriverStatus status,
        LocalDateTime createdAt,
        LocalDateTime updatedAt
) {
    /**
     * {@code today} is passed in rather than read here, for the same reasons as in
     * {@link VehicleDocumentResponse}: every driver in one response is judged
     * against the same date, and the rule is testable without waiting a day.
     *
     * <p>A licence is a dated paper like any other, so it reports the same status a
     * vehicle document does and honours the same warning window.
     */
    public static DriverResponse from(Driver driver, LocalDate today, int warningDays) {
        LocalDate expiry = driver.getLicenceExpiryDate();
        return new DriverResponse(
                driver.getId(),
                driver.getFullName(),
                driver.getPhone(),
                driver.getLicenceNumber(),
                expiry,
                DocumentExpiryStatus.of(expiry, today, warningDays),
                expiry == null ? null : ChronoUnit.DAYS.between(today, expiry),
                driver.getNationalId(),
                driver.getDateOfBirth(),
                driver.getEmail(),
                driver.getAddress(),
                driver.getJoiningDate(),
                driver.getPhotoUpdatedAt() != null,
                driver.getPhotoUpdatedAt(),
                driver.getStatus(),
                driver.getCreatedAt(),
                driver.getUpdatedAt()
        );
    }
}
