package com.example.stark_group_vms.controller;

import com.example.stark_group_vms.dto.AssignmentFilter;
import com.example.stark_group_vms.dto.DriverAssignmentResponse;
import com.example.stark_group_vms.dto.PagedResponse;
import com.example.stark_group_vms.service.AssignmentService;
import org.springframework.format.annotation.DateTimeFormat;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.RestController;

import java.time.LocalDate;

/**
 * Read-only: the history is written when a driver is assigned or released, never
 * through this endpoint. One vehicle's history, one driver's, and the whole
 * fleet's are the same question with a different filter.
 */
@RestController
@RequestMapping("/api/assignments")
public class AssignmentController {

    private final AssignmentService assignmentService;

    public AssignmentController(AssignmentService assignmentService) {
        this.assignmentService = assignmentService;
    }

    @GetMapping
    public ResponseEntity<PagedResponse<DriverAssignmentResponse>> getAssignments(
            @RequestParam(defaultValue = "0") int page,
            @RequestParam(defaultValue = "10") int size,
            @RequestParam(required = false) String search,
            @RequestParam(required = false) Long vehicleId,
            @RequestParam(required = false) Long driverId,
            @RequestParam(required = false) Boolean active,
            @RequestParam(required = false)
            @DateTimeFormat(iso = DateTimeFormat.ISO.DATE) LocalDate from,
            @RequestParam(required = false)
            @DateTimeFormat(iso = DateTimeFormat.ISO.DATE) LocalDate to,
            @RequestParam(required = false) String sortBy,
            @RequestParam(required = false) String sortDir) {
        AssignmentFilter filter =
                new AssignmentFilter(search, vehicleId, driverId, active, from, to);
        return ResponseEntity.ok(PagedResponse.from(
                assignmentService.getAssignments(page, size, sortBy, sortDir, filter)));
    }
}
