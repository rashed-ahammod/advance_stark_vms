package com.example.stark_group_vms.controller;

import com.example.stark_group_vms.dto.VehicleOverviewResponse;
import com.example.stark_group_vms.service.VehicleOverviewService;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RestController;

/**
 * A read-only sub-resource of a vehicle, in its own controller like the vehicle's
 * documents and photo. There is nothing to write here: everything in an overview
 * is written through the endpoint that owns it.
 */
@RestController
@RequestMapping("/api/vehicles/{vehicleId}/overview")
public class VehicleOverviewController {

    private final VehicleOverviewService vehicleOverviewService;

    public VehicleOverviewController(VehicleOverviewService vehicleOverviewService) {
        this.vehicleOverviewService = vehicleOverviewService;
    }

    @GetMapping
    public ResponseEntity<VehicleOverviewResponse> getOverview(@PathVariable Long vehicleId) {
        return ResponseEntity.ok(vehicleOverviewService.getOverview(vehicleId));
    }
}
