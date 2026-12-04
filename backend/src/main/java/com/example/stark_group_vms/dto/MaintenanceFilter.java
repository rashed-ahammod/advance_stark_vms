package com.example.stark_group_vms.dto;

import com.example.stark_group_vms.enums.MaintenanceType;

import java.time.LocalDate;

/** The optional narrowing a maintenance list may carry. */
public record MaintenanceFilter(
        String search,
        MaintenanceType maintenanceType,
        Long vehicleId,
        LocalDate from,
        LocalDate to
) {
}
