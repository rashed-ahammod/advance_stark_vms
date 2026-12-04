package com.example.stark_group_vms.dto;

import java.math.BigDecimal;
import java.time.LocalDate;
import java.util.List;

/**
 * Everything a vehicle's own screen shows, in one request.
 *
 * <p>Composed of the responses the separate endpoints already return - the same
 * vehicle, the same driver, the same document, the same alert - rather than
 * flattened into a new shape. A client that can render a document row can render
 * the one in here, and no field exists in two versions that could come to
 * disagree.
 *
 * <p>It replaces no endpoint. A screen that needs the whole paged document list
 * still asks for it; this is the summary a detail view opens with, which is
 * otherwise five or six requests whose answers arrive at different moments.
 *
 * @param alerts this vehicle's share of {@code GET /api/dashboard/alerts}, worst
 *               first - the same alerts the fleet feed reports, including the
 *               licence of whoever is holding it
 */
public record VehicleOverviewResponse(
        LocalDate asOf,
        VehicleResponse vehicle,
        DriverResponse driver,
        DocumentOverview documents,
        MaintenanceOverview maintenance,
        AssignmentOverview assignments,
        List<FleetAlertResponse> alerts
) {
    /**
     * The vehicle's papers. The buckets are the whole of its current set, so
     * {@code expired + expiringSoon + valid + noExpiry} equals {@code total}.
     *
     * @param total current papers; a renewed one moves to {@code archived}
     * @param nextToExpire the soonest to lapse of those that have an expiry date,
     *                     expired ones included - what a screen puts at the top.
     *                     Null when the vehicle has no dated paper at all
     */
    public record DocumentOverview(
            long total,
            long expired,
            long expiringSoon,
            long valid,
            long noExpiry,
            long archived,
            int warningDays,
            VehicleDocumentResponse nextToExpire
    ) {
    }

    /**
     * @param totalCost every service ever recorded on this vehicle, summed
     * @param lastService the most recent service, or null if it has never had one
     * @param nextServiceDate the plan made at that service, or null if none was
     *                        made. Older records' plans are history; see section
     *                        1.7 of API.md
     * @param daysUntilNextService negative once overdue; null when there is no plan
     */
    public record MaintenanceOverview(
            long totalRecords,
            BigDecimal totalCost,
            MaintenanceRecordResponse lastService,
            LocalDate nextServiceDate,
            Long daysUntilNextService
    ) {
    }

    /**
     * @param total spells in this vehicle's history, the open one included
     * @param current the spell still running, or null when nobody is holding it
     */
    public record AssignmentOverview(
            long total,
            DriverAssignmentResponse current
    ) {
    }
}
