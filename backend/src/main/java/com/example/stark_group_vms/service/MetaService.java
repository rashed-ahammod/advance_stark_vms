package com.example.stark_group_vms.service;

import com.example.stark_group_vms.config.DocumentProperties;
import com.example.stark_group_vms.config.ExportProperties;
import com.example.stark_group_vms.config.PhotoProperties;
import com.example.stark_group_vms.config.StorageProperties;
import com.example.stark_group_vms.dto.MetaResponse;
import com.example.stark_group_vms.dto.MetaResponse.Enums;
import com.example.stark_group_vms.dto.MetaResponse.Limits;
import com.example.stark_group_vms.dto.MetaResponse.ListMeta;
import com.example.stark_group_vms.enums.AlertSeverity;
import com.example.stark_group_vms.enums.AlertType;
import com.example.stark_group_vms.enums.DocumentExpiryStatus;
import com.example.stark_group_vms.enums.DocumentType;
import com.example.stark_group_vms.enums.DriverStatus;
import com.example.stark_group_vms.enums.FuelType;
import com.example.stark_group_vms.enums.MaintenanceType;
import com.example.stark_group_vms.enums.VehicleStatus;
import com.example.stark_group_vms.enums.VehicleType;
import org.springframework.stereotype.Service;

import java.util.Arrays;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.Set;

/**
 * Assembles the reference data from the constants that already govern the API.
 * Nothing here is a second copy: the enum values come from the enums themselves,
 * the transition matrix from {@code VehicleStatus}, the sortable fields from the
 * services that reject anything else, and the limits from the configuration the
 * uploads are checked against.
 */
@Service
public class MetaService {

    private final StorageProperties storageProperties;
    private final DocumentProperties documentProperties;
    private final PhotoProperties photoProperties;
    private final ExportProperties exportProperties;

    public MetaService(StorageProperties storageProperties,
                       DocumentProperties documentProperties,
                       PhotoProperties photoProperties,
                       ExportProperties exportProperties) {
        this.storageProperties = storageProperties;
        this.documentProperties = documentProperties;
        this.photoProperties = photoProperties;
        this.exportProperties = exportProperties;
    }

    public MetaResponse getMeta() {
        return new MetaResponse(enums(), transitions(), lists(), limits());
    }

    private Enums enums() {
        return new Enums(
                names(VehicleType.values()),
                names(FuelType.values()),
                names(VehicleStatus.values()),
                names(DriverStatus.values()),
                names(DocumentType.values()),
                names(MaintenanceType.values()),
                names(DocumentExpiryStatus.values()),
                names(AlertType.values()),
                names(AlertSeverity.values()));
    }

    private static List<String> names(Enum<?>[] values) {
        return Arrays.stream(values).map(Enum::name).toList();
    }

    /**
     * Which status each status may move to, so a client can decide which buttons to
     * offer before it has a particular vehicle in hand. For one vehicle,
     * {@code GET /api/vehicles/{id}/status} answers the same question about its
     * current state.
     */
    private Map<VehicleStatus, List<VehicleStatus>> transitions() {
        Map<VehicleStatus, List<VehicleStatus>> matrix = new LinkedHashMap<>();
        for (VehicleStatus status : VehicleStatus.values()) {
            matrix.put(status, status.allowedTransitions().stream()
                    .sorted()
                    .toList());
        }
        return matrix;
    }

    private MetaResponse.Lists lists() {
        return new MetaResponse.Lists(
                new ListMeta(sorted(VehicleService.SORTABLE_FIELDS),
                        VehicleService.DEFAULT_SORT_BY, VehicleService.DEFAULT_SORT_DIR),
                new ListMeta(sorted(DriverService.SORTABLE_FIELDS),
                        DriverService.DEFAULT_SORT_BY, DriverService.DEFAULT_SORT_DIR),
                new ListMeta(sorted(VehicleDocumentService.SORTABLE_FIELDS),
                        VehicleDocumentService.DEFAULT_SORT_BY,
                        VehicleDocumentService.DEFAULT_SORT_DIR),
                new ListMeta(sorted(MaintenanceService.SORTABLE_FIELDS),
                        MaintenanceService.DEFAULT_SORT_BY,
                        MaintenanceService.DEFAULT_SORT_DIR),
                new ListMeta(sorted(AssignmentService.SORTABLE_FIELDS),
                        AssignmentService.DEFAULT_SORT_BY,
                        AssignmentService.DEFAULT_SORT_DIR));
    }

    private static List<String> sorted(Set<String> fields) {
        return fields.stream().sorted().toList();
    }

    private Limits limits() {
        return new Limits(
                VehicleService.MAX_PAGE_SIZE,
                DEFAULT_PAGE_SIZE,
                storageProperties.getMaxFileSize().toBytes(),
                storageProperties.getMaxFileSize().toMegabytes() + " MB",
                storageProperties.getAllowedContentTypes(),
                photoProperties.getMaxFileSize().toBytes(),
                photoProperties.getMaxFileSize().toMegabytes() + " MB",
                photoProperties.getAllowedContentTypes(),
                exportProperties.getMaxRows(),
                documentProperties.getExpiryWarningDays());
    }

    /** The {@code size} a list uses when a request names none; set on the controllers. */
    private static final int DEFAULT_PAGE_SIZE = 10;
}
