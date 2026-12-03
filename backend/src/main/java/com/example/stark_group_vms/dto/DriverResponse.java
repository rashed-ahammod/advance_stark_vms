package com.example.stark_group_vms.dto;

import com.example.stark_group_vms.entity.Driver;
import com.example.stark_group_vms.enums.DriverStatus;

import java.time.LocalDate;
import java.time.LocalDateTime;

public record DriverResponse(
        Long id,
        String fullName,
        String phone,
        String licenceNumber,
        LocalDate licenceExpiryDate,
        String nationalId,
        LocalDate dateOfBirth,
        String email,
        String address,
        LocalDate joiningDate,
        DriverStatus status,
        LocalDateTime createdAt,
        LocalDateTime updatedAt
) {
    public static DriverResponse from(Driver driver) {
        return new DriverResponse(
                driver.getId(),
                driver.getFullName(),
                driver.getPhone(),
                driver.getLicenceNumber(),
                driver.getLicenceExpiryDate(),
                driver.getNationalId(),
                driver.getDateOfBirth(),
                driver.getEmail(),
                driver.getAddress(),
                driver.getJoiningDate(),
                driver.getStatus(),
                driver.getCreatedAt(),
                driver.getUpdatedAt()
        );
    }
}
