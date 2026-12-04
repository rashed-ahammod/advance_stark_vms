package com.example.stark_group_vms.dto;

import java.math.BigDecimal;
import java.time.LocalDate;

/**
 * Everything the dashboard shows, in one request. Every number is counted from
 * real rows at the moment of the call; nothing is cached, seeded or stored.
 *
 * <p>The sections are nested records rather than separate files because they have
 * no meaning apart from this response - a client reads them as one object.
 */
public record DashboardSummaryResponse(
        LocalDate asOf,
        VehicleSummary vehicles,
        DriverSummary drivers,
        DocumentSummary documents,
        MaintenanceSummary maintenance
) {

    /**
     * {@code active} is {@code available + inUse}: a vehicle in service, whether it
     * happens to be on the road at this moment or waiting for its next trip. A
     * vehicle in the workshop or retired is not active.
     */
    public record VehicleSummary(
            long total,
            long active,
            long available,
            long inUse,
            long underMaintenance,
            long inactive,
            long withDriver,
            long withoutDriver
    ) {
    }

    public record DriverSummary(
            long total,
            long active,
            long onLeave,
            long suspended,
            long inactive,
            long assigned,
            long unassigned,
            LicenceSummary licences
    ) {
    }

    /**
     * Driver licences counted by expiry, the same four states a vehicle document
     * reports. Nested rather than flattened so the driver figures stay readable, and
     * because a licence is a different thing from the driver holding it.
     *
     * <p>The four counts partition the drivers, so they add up to
     * {@code drivers.total}.
     */
    public record LicenceSummary(
            long expired,
            long expiringSoon,
            long valid,
            long noExpiry,
            int warningDays
    ) {
    }

    /**
     * The same four states a document reports, counted across the fleet.
     *
     * <p>Only current papers are counted. A renewed insurance did expire, but it is
     * not a problem any more, and counting it would mean {@code expired} could never
     * fall however diligently the paperwork was kept up. The replaced papers are
     * reported on their own, as {@code archived}.
     *
     * <p>{@code total} is therefore the current papers, and the four states add up
     * to it. The whole table is {@code total + archived}.
     */
    public record DocumentSummary(
            long total,
            long expired,
            long expiringSoon,
            long valid,
            long noExpiry,
            long archived,
            int warningDays
    ) {
    }

    public record MaintenanceSummary(
            long totalRecords,
            BigDecimal totalCost,
            long recordsLast30Days,
            BigDecimal costLast30Days,
            LocalDate lastServiceDate,
            long dueInNext30Days
    ) {
    }
}
