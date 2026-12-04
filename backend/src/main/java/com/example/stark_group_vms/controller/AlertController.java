package com.example.stark_group_vms.controller;

import com.example.stark_group_vms.dto.AlertFilter;
import com.example.stark_group_vms.dto.FleetAlertResponse;
import com.example.stark_group_vms.dto.PagedResponse;
import com.example.stark_group_vms.enums.AlertSeverity;
import com.example.stark_group_vms.enums.AlertType;
import com.example.stark_group_vms.service.AlertService;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.RestController;

/**
 * Sits under the dashboard rather than beside the vehicles and drivers it talks
 * about: it is the dashboard's list of what needs attention, and the counts it
 * matches live in {@code /api/dashboard/summary}.
 *
 * <p>Read-only, and there is nothing to acknowledge or dismiss. An alert is true
 * while its date says so and gone the moment the paper is renewed or the service
 * recorded, so a "dismiss" would only hide a problem that still exists.
 */
@RestController
@RequestMapping("/api/dashboard")
public class AlertController {

    private final AlertService alertService;

    public AlertController(AlertService alertService) {
        this.alertService = alertService;
    }

    @GetMapping("/alerts")
    public ResponseEntity<PagedResponse<FleetAlertResponse>> getAlerts(
            @RequestParam(defaultValue = "0") int page,
            @RequestParam(defaultValue = "10") int size,
            @RequestParam(required = false) AlertSeverity severity,
            @RequestParam(required = false) AlertType type) {
        return ResponseEntity.ok(PagedResponse.from(
                alertService.getAlerts(page, size, new AlertFilter(severity, type))));
    }
}
