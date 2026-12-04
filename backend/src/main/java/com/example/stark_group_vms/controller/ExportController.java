package com.example.stark_group_vms.controller;

import com.example.stark_group_vms.dto.AssignmentFilter;
import com.example.stark_group_vms.dto.CsvExport;
import com.example.stark_group_vms.dto.DocumentFilter;
import com.example.stark_group_vms.dto.DriverFilter;
import com.example.stark_group_vms.dto.MaintenanceFilter;
import com.example.stark_group_vms.dto.VehicleFilter;
import com.example.stark_group_vms.enums.DocumentExpiryStatus;
import com.example.stark_group_vms.enums.DocumentType;
import com.example.stark_group_vms.enums.DriverStatus;
import com.example.stark_group_vms.enums.FuelType;
import com.example.stark_group_vms.enums.MaintenanceType;
import com.example.stark_group_vms.enums.VehicleStatus;
import com.example.stark_group_vms.enums.VehicleType;
import com.example.stark_group_vms.service.ExportService;
import org.springframework.format.annotation.DateTimeFormat;
import org.springframework.http.ContentDisposition;
import org.springframework.http.HttpHeaders;
import org.springframework.http.MediaType;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.RestController;

import java.nio.charset.StandardCharsets;
import java.time.LocalDate;

/**
 * The lists as CSV, under their own prefix rather than as {@code /api/vehicles/export}:
 * that path has to be told apart from {@code /api/vehicles/{id}} by precedence
 * rules, and one place for every export is easier to find than five.
 *
 * <p>Each endpoint takes the filters and sort of the list it exports, and no
 * {@code page} or {@code size}: an export is the whole filtered set. Too large an
 * export is refused with a `400` naming the number of rows, never truncated.
 */
@RestController
@RequestMapping("/api/export")
public class ExportController {

    private final ExportService exportService;

    public ExportController(ExportService exportService) {
        this.exportService = exportService;
    }

    @GetMapping("/vehicles")
    public ResponseEntity<byte[]> exportVehicles(
            @RequestParam(required = false) String search,
            @RequestParam(required = false) VehicleStatus status,
            @RequestParam(required = false) VehicleType vehicleType,
            @RequestParam(required = false) FuelType fuelType,
            @RequestParam(required = false) Long driverId,
            @RequestParam(required = false) Boolean assigned,
            @RequestParam(required = false) String sortBy,
            @RequestParam(required = false) String sortDir) {
        return csv(exportService.exportVehicles(sortBy, sortDir, new VehicleFilter(
                search, status, vehicleType, fuelType, driverId, assigned)));
    }

    @GetMapping("/drivers")
    public ResponseEntity<byte[]> exportDrivers(
            @RequestParam(required = false) String search,
            @RequestParam(required = false) DriverStatus status,
            @RequestParam(required = false) DocumentExpiryStatus licenceExpiryStatus,
            @RequestParam(required = false) Boolean assigned,
            @RequestParam(required = false) String sortBy,
            @RequestParam(required = false) String sortDir) {
        return csv(exportService.exportDrivers(sortBy, sortDir, new DriverFilter(
                search, status, licenceExpiryStatus, assigned)));
    }

    @GetMapping("/documents")
    public ResponseEntity<byte[]> exportDocuments(
            @RequestParam(required = false) String search,
            @RequestParam(required = false) DocumentType documentType,
            @RequestParam(required = false) DocumentExpiryStatus expiryStatus,
            @RequestParam(required = false) Long vehicleId,
            @RequestParam(defaultValue = "false") boolean archived,
            @RequestParam(required = false) String sortBy,
            @RequestParam(required = false) String sortDir) {
        return csv(exportService.exportDocuments(sortBy, sortDir, new DocumentFilter(
                search, documentType, expiryStatus, vehicleId, archived)));
    }

    @GetMapping("/maintenance")
    public ResponseEntity<byte[]> exportMaintenance(
            @RequestParam(required = false) String search,
            @RequestParam(required = false) MaintenanceType maintenanceType,
            @RequestParam(required = false) Long vehicleId,
            @RequestParam(required = false)
            @DateTimeFormat(iso = DateTimeFormat.ISO.DATE) LocalDate from,
            @RequestParam(required = false)
            @DateTimeFormat(iso = DateTimeFormat.ISO.DATE) LocalDate to,
            @RequestParam(required = false) String sortBy,
            @RequestParam(required = false) String sortDir) {
        return csv(exportService.exportMaintenance(sortBy, sortDir, new MaintenanceFilter(
                search, maintenanceType, vehicleId, from, to)));
    }

    @GetMapping("/assignments")
    public ResponseEntity<byte[]> exportAssignments(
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
        return csv(exportService.exportAssignments(sortBy, sortDir, new AssignmentFilter(
                search, vehicleId, driverId, active, from, to)));
    }

    /**
     * {@code attachment}, unlike a photo: a CSV is saved and opened in a
     * spreadsheet, never rendered in the page. The name carries the export's date.
     */
    private ResponseEntity<byte[]> csv(CsvExport export) {
        ContentDisposition disposition = ContentDisposition.attachment()
                .filename(export.fileName(), StandardCharsets.UTF_8)
                .build();
        return ResponseEntity.ok()
                .header(HttpHeaders.CONTENT_DISPOSITION, disposition.toString())
                .contentType(new MediaType("text", "csv", StandardCharsets.UTF_8))
                .contentLength(export.content().length)
                .body(export.content());
    }
}
