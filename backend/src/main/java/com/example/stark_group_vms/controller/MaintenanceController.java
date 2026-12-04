package com.example.stark_group_vms.controller;

import com.example.stark_group_vms.dto.MaintenanceFilter;
import com.example.stark_group_vms.dto.MaintenanceRecordResponse;
import com.example.stark_group_vms.dto.PagedResponse;
import com.example.stark_group_vms.enums.MaintenanceType;
import com.example.stark_group_vms.service.MaintenanceService;
import org.springframework.format.annotation.DateTimeFormat;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.RestController;

import java.time.LocalDate;

/**
 * A read-only view across every vehicle's maintenance. Recording and editing stay
 * on the vehicle the work was done to; this answers the questions that span the
 * fleet, such as what one workshop has handled this quarter.
 */
@RestController
@RequestMapping("/api/maintenance")
public class MaintenanceController {

    private final MaintenanceService maintenanceService;

    public MaintenanceController(MaintenanceService maintenanceService) {
        this.maintenanceService = maintenanceService;
    }

    @GetMapping
    public ResponseEntity<PagedResponse<MaintenanceRecordResponse>> getRecords(
            @RequestParam(defaultValue = "0") int page,
            @RequestParam(defaultValue = "10") int size,
            @RequestParam(required = false) String search,
            @RequestParam(required = false) MaintenanceType maintenanceType,
            @RequestParam(required = false) Long vehicleId,
            @RequestParam(required = false)
            @DateTimeFormat(iso = DateTimeFormat.ISO.DATE) LocalDate from,
            @RequestParam(required = false)
            @DateTimeFormat(iso = DateTimeFormat.ISO.DATE) LocalDate to,
            @RequestParam(required = false) String sortBy,
            @RequestParam(required = false) String sortDir) {
        MaintenanceFilter filter =
                new MaintenanceFilter(search, maintenanceType, vehicleId, from, to);
        return ResponseEntity.ok(PagedResponse.from(
                maintenanceService.getRecords(page, size, sortBy, sortDir, filter)));
    }
}
