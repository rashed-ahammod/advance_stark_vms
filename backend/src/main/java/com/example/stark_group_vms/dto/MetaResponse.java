package com.example.stark_group_vms.dto;

import com.example.stark_group_vms.enums.VehicleStatus;

import java.util.List;
import java.util.Map;

/**
 * The reference data a client needs to build its own forms: every enum's values,
 * the status moves a vehicle may make, what each list can be sorted by, and the
 * limits a request has to respect.
 *
 * <p>All of it is read from the same constants the application validates requests
 * against, so this cannot describe an API different from the one being served. A
 * client that reads it does not have to restate those values, and a value added
 * here reaches every client without any of them being rebuilt.
 *
 * <p>Display labels are deliberately absent. Turning {@code AC_SERVICE} into
 * words is presentation, and a mechanical rendering would produce "Cng" and "Ac
 * Service"; the wording - and its translation - belongs to the client.
 */
public record MetaResponse(
        Enums enums,
        Map<VehicleStatus, List<VehicleStatus>> vehicleStatusTransitions,
        Lists lists,
        Limits limits
) {

    /** Every enum value the API accepts, in the order it is declared. */
    public record Enums(
            List<String> vehicleType,
            List<String> fuelType,
            List<String> vehicleStatus,
            List<String> driverStatus,
            List<String> documentType,
            List<String> maintenanceType,
            List<String> expiryStatus,
            List<String> alertType,
            List<String> alertSeverity
    ) {
    }

    public record Lists(
            ListMeta vehicles,
            ListMeta drivers,
            ListMeta documents,
            ListMeta maintenance,
            ListMeta assignments
    ) {
    }

    /**
     * {@code sortableFields} is sorted alphabetically, which is how the error for a
     * rejected {@code sortBy} lists them too. The defaults are what the list uses
     * when a request names no sort at all.
     */
    public record ListMeta(
            List<String> sortableFields,
            String defaultSortBy,
            String defaultSortDir
    ) {
    }

    public record Limits(
            int maxPageSize,
            int defaultPageSize,
            long maxDocumentSizeBytes,
            String maxDocumentSize,
            List<String> allowedDocumentContentTypes,
            long maxPhotoSizeBytes,
            String maxPhotoSize,
            List<String> allowedPhotoContentTypes,
            int maxExportRows,
            int documentExpiryWarningDays
    ) {
    }
}
