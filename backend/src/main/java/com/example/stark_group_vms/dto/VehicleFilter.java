package com.example.stark_group_vms.dto;

import com.example.stark_group_vms.enums.FuelType;
import com.example.stark_group_vms.enums.VehicleStatus;
import com.example.stark_group_vms.enums.VehicleType;

/**
 * The optional narrowing a vehicle list request may carry. Every field is
 * nullable and a null one simply does not narrow anything, so the same object
 * describes both "everything" and a fully specified query.
 *
 * <p>{@code driverId} picks out the one vehicle a driver holds. {@code assigned}
 * narrows to vehicles that have a driver or have none, which is what the
 * dashboard's withDriver and withoutDriver figures count.
 */
public record VehicleFilter(
        String search,
        VehicleStatus status,
        VehicleType vehicleType,
        FuelType fuelType,
        Long driverId,
        Boolean assigned
) {
}
