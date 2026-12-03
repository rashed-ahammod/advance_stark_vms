package com.example.stark_group_vms.dto;

import com.example.stark_group_vms.entity.Vehicle;
import com.example.stark_group_vms.enums.VehicleStatus;

import java.util.List;

/**
 * What a client needs to render a status control: where the vehicle is now, and
 * which moves it may offer. Keeps the transition rules in one place instead of
 * duplicating them in every client.
 */
public record VehicleStatusResponse(
        Long vehicleId,
        String vehicleNumber,
        VehicleStatus status,
        List<VehicleStatus> allowedTransitions,
        boolean driverAssigned
) {
    public static VehicleStatusResponse from(Vehicle vehicle) {
        return new VehicleStatusResponse(
                vehicle.getId(),
                vehicle.getVehicleNumber(),
                vehicle.getStatus(),
                List.copyOf(vehicle.getStatus().allowedTransitions()),
                vehicle.getDriver() != null
        );
    }
}
