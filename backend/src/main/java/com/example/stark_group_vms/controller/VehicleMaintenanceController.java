package com.example.stark_group_vms.controller;

import com.example.stark_group_vms.dto.MaintenanceRecordResponse;
import com.example.stark_group_vms.dto.PagedResponse;
import com.example.stark_group_vms.entity.MaintenanceRecord;
import com.example.stark_group_vms.service.MaintenanceService;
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

/**
 * A vehicle's maintenance history. Like documents, every path is scoped by
 * vehicle, so a record is only reachable through the vehicle it belongs to.
 */
@RestController
@RequestMapping("/api/vehicles/{vehicleId}/maintenance")
public class VehicleMaintenanceController {

    private final MaintenanceService maintenanceService;

    public VehicleMaintenanceController(MaintenanceService maintenanceService) {
        this.maintenanceService = maintenanceService;
    }

    @GetMapping
    public ResponseEntity<PagedResponse<MaintenanceRecordResponse>> getHistory(
            @PathVariable Long vehicleId,
            @RequestParam(defaultValue = "0") int page,
            @RequestParam(defaultValue = "10") int size,
            @RequestParam(required = false) String sortBy,
            @RequestParam(required = false) String sortDir) {
        return ResponseEntity.ok(PagedResponse.from(
                maintenanceService.getHistory(vehicleId, page, size, sortBy, sortDir)));
    }

    @GetMapping("/{recordId}")
    public ResponseEntity<MaintenanceRecordResponse> getRecord(
            @PathVariable Long vehicleId,
            @PathVariable Long recordId) {
        return ResponseEntity.ok(maintenanceService.getRecord(vehicleId, recordId));
    }

    @PostMapping
    public ResponseEntity<MaintenanceRecordResponse> createRecord(
            @PathVariable Long vehicleId,
            @Valid @RequestBody MaintenanceRecord record) {
        MaintenanceRecordResponse created = maintenanceService.createRecord(vehicleId, record);
        return ResponseEntity.status(HttpStatus.CREATED).body(created);
    }

    @PutMapping("/{recordId}")
    public ResponseEntity<MaintenanceRecordResponse> updateRecord(
            @PathVariable Long vehicleId,
            @PathVariable Long recordId,
            @Valid @RequestBody MaintenanceRecord record) {
        return ResponseEntity.ok(maintenanceService.updateRecord(vehicleId, recordId, record));
    }

    @DeleteMapping("/{recordId}")
    public ResponseEntity<Void> deleteRecord(
            @PathVariable Long vehicleId,
            @PathVariable Long recordId) {
        maintenanceService.deleteRecord(vehicleId, recordId);
        return ResponseEntity.noContent().build();
    }
}
