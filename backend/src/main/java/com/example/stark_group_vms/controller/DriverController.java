package com.example.stark_group_vms.controller;

import com.example.stark_group_vms.dto.DriverFilter;
import com.example.stark_group_vms.dto.DriverResponse;
import com.example.stark_group_vms.dto.PagedResponse;
import com.example.stark_group_vms.dto.VehicleResponse;
import com.example.stark_group_vms.entity.Driver;
import com.example.stark_group_vms.enums.DocumentExpiryStatus;
import com.example.stark_group_vms.enums.DriverStatus;
import com.example.stark_group_vms.service.DriverService;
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
@RequestMapping("/api/drivers")
public class DriverController {

    private final DriverService driverService;

    public DriverController(DriverService driverService) {
        this.driverService = driverService;
    }

    @GetMapping
    public ResponseEntity<PagedResponse<DriverResponse>> getDrivers(
            @RequestParam(defaultValue = "0") int page,
            @RequestParam(defaultValue = "10") int size,
            @RequestParam(required = false) String search,
            @RequestParam(required = false) DriverStatus status,
            @RequestParam(required = false) DocumentExpiryStatus licenceExpiryStatus,
            @RequestParam(required = false) Boolean assigned,
            @RequestParam(required = false) String sortBy,
            @RequestParam(required = false) String sortDir) {
        DriverFilter filter = new DriverFilter(search, status, licenceExpiryStatus, assigned);
        return ResponseEntity.ok(PagedResponse.from(
                driverService.getDrivers(page, size, sortBy, sortDir, filter)));
    }

    @GetMapping("/{id}")
    public ResponseEntity<DriverResponse> getDriverById(@PathVariable Long id) {
        return ResponseEntity.ok(driverService.getDriverById(id));
    }

    /**
     * 204 rather than 404 when the driver holds no vehicle: the driver was found and
     * the answer is "none", which a client can tell apart from a driver that does
     * not exist without parsing an error body.
     */
    @GetMapping("/{id}/vehicle")
    public ResponseEntity<VehicleResponse> getAssignedVehicle(@PathVariable Long id) {
        return driverService.getAssignedVehicle(id)
                .map(ResponseEntity::ok)
                .orElseGet(() -> ResponseEntity.noContent().build());
    }

    @PostMapping
    public ResponseEntity<DriverResponse> createDriver(@Valid @RequestBody Driver driver) {
        DriverResponse created = driverService.createDriver(driver);
        return ResponseEntity.status(HttpStatus.CREATED).body(created);
    }

    @PutMapping("/{id}")
    public ResponseEntity<DriverResponse> updateDriver(
            @PathVariable Long id,
            @Valid @RequestBody Driver driver) {
        return ResponseEntity.ok(driverService.updateDriver(id, driver));
    }

    @DeleteMapping("/{id}")
    public ResponseEntity<Void> deleteDriver(@PathVariable Long id) {
        driverService.deleteDriver(id);
        return ResponseEntity.noContent().build();
    }
}
