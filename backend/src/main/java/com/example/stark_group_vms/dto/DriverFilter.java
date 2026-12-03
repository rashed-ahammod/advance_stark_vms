package com.example.stark_group_vms.dto;

import com.example.stark_group_vms.enums.DriverStatus;

/** The optional narrowing a driver list request may carry. See {@link VehicleFilter}. */
public record DriverFilter(
        String search,
        DriverStatus status
) {
}
