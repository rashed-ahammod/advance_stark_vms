package com.example.stark_group_vms.controller;

import com.example.stark_group_vms.dto.PagedResponse;
import com.example.stark_group_vms.dto.VehicleFilter;
import com.example.stark_group_vms.dto.VehicleResponse;
import com.example.stark_group_vms.dto.VehicleStatusResponse;
import com.example.stark_group_vms.entity.Vehicle;
import com.example.stark_group_vms.enums.FuelType;
import com.example.stark_group_vms.enums.VehicleStatus;
import com.example.stark_group_vms.enums.VehicleType;
import com.example.stark_group_vms.service.VehicleService;
import jakarta.validation.Valid;
import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.DeleteMapping;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.PutMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.RestController;

@RestController
@RequestMapping("/api/vehicles")
public class VehicleController {

    private final VehicleService vehicleService;

    public VehicleController(VehicleService vehicleService) {
        this.vehicleService = vehicleService;
    }

    @GetMapping
    public ResponseEntity<PagedResponse<VehicleResponse>> getVehicles(
            @RequestParam(defaultValue = "0") int page,
            @RequestParam(defaultValue = "10") int size,
            @RequestParam(required = false) String search,
            @RequestParam(required = false) VehicleStatus status,
            @RequestParam(required = false) VehicleType vehicleType,
            @RequestParam(required = false) FuelType fuelType,
            @RequestParam(required = false) Long driverId,
            @RequestParam(required = false) Boolean assigned,
            @RequestParam(required = false) String sortBy,
            @RequestParam(required = false) String sortDir) {
        VehicleFilter filter = new VehicleFilter(
                search, status, vehicleType, fuelType, driverId, assigned);
        return ResponseEntity.ok(PagedResponse.from(
                vehicleService.getVehicles(page, size, sortBy, sortDir, filter)));
    }

    @GetMapping("/{id}")
    public ResponseEntity<VehicleResponse> getVehicleById(@PathVariable Long id) {
        return ResponseEntity.ok(vehicleService.getVehicleById(id));
    }

    @PostMapping
    public ResponseEntity<VehicleResponse> createVehicle(@Valid @RequestBody Vehicle vehicle) {
        VehicleResponse created = vehicleService.createVehicle(vehicle);
        return ResponseEntity.status(HttpStatus.CREATED).body(created);
    }

    @PutMapping("/{id}")
    public ResponseEntity<VehicleResponse> updateVehicle(
            @PathVariable Long id,
            @Valid @RequestBody Vehicle vehicle) {
        return ResponseEntity.ok(vehicleService.updateVehicle(id, vehicle));
    }

    @GetMapping("/{vehicleId}/status")
    public ResponseEntity<VehicleStatusResponse> getVehicleStatus(@PathVariable Long vehicleId) {
        return ResponseEntity.ok(vehicleService.getStatus(vehicleId));
    }

    @PutMapping("/{vehicleId}/status/{status}")
    public ResponseEntity<VehicleResponse> changeVehicleStatus(
            @PathVariable Long vehicleId,
            @PathVariable VehicleStatus status) {
        return ResponseEntity.ok(vehicleService.changeStatus(vehicleId, status));
    }

    @PutMapping("/{vehicleId}/driver/{driverId}")
    public ResponseEntity<VehicleResponse> assignDriver(
            @PathVariable Long vehicleId,
            @PathVariable Long driverId) {
        return ResponseEntity.ok(vehicleService.assignDriver(vehicleId, driverId));
    }

    @DeleteMapping("/{vehicleId}/driver")
    public ResponseEntity<VehicleResponse> unassignDriver(@PathVariable Long vehicleId) {
        return ResponseEntity.ok(vehicleService.unassignDriver(vehicleId));
    }

    @DeleteMapping("/{id}")
    public ResponseEntity<Void> deleteVehicle(@PathVariable Long id) {
        vehicleService.deleteVehicle(id);
        return ResponseEntity.noContent().build();
    }
}
