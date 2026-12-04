package com.example.stark_group_vms.dto;

import com.example.stark_group_vms.entity.Driver;
import com.example.stark_group_vms.entity.MaintenanceRecord;
import com.example.stark_group_vms.entity.Vehicle;
import com.example.stark_group_vms.entity.VehicleDocument;
import com.example.stark_group_vms.enums.AlertSeverity;
import com.example.stark_group_vms.enums.AlertType;

import java.time.LocalDate;
import java.time.temporal.ChronoUnit;

/**
 * One thing that needs attention. Every alert has the same shape whatever it is
 * about, so a client renders one row type and one list rather than three.
 *
 * <p>Deliberately no message text. Turning an alert into a sentence is
 * presentation, exactly as turning {@code AC_SERVICE} into words is, and this API
 * leaves that to the client throughout - see {@code GET /api/meta}. What is here
 * is what a sentence would need: the kind of problem, how urgent it is, who it is
 * about, the date, and how many days away that date is.
 *
 * <p>The fields that do not apply to a kind of alert are null. A licence alert has
 * no {@code referenceId} because the licence is a field on the driver rather than
 * a row of its own; a document alert names the vehicle and, when that vehicle has
 * a driver, the driver too.
 *
 * @param vehicleId the vehicle concerned, or null for a driver with no vehicle
 * @param driverId the driver concerned, or null when the alert is about a vehicle
 *                 that nobody is holding
 * @param referenceId the document or maintenance record the alert is about; null
 *                    for a licence
 * @param referenceType that row's own type - a {@code DocumentType} or a
 *                      {@code MaintenanceType} - as its enum name; null for a licence
 * @param dueDate the date in question: an expiry date, or a next service date
 * @param daysRemaining days from today to {@code dueDate}; negative once passed,
 *                      so a client can show "14 days left" or "34 days overdue"
 *                      from one number
 */
public record FleetAlertResponse(
        AlertType type,
        AlertSeverity severity,
        Long vehicleId,
        String vehicleNumber,
        Long driverId,
        String driverName,
        Long referenceId,
        String referenceType,
        LocalDate dueDate,
        long daysRemaining
) {
    /**
     * A vehicle document. {@code holder} is the driver currently holding the
     * vehicle, or null: a lapsed paper matters more when somebody is driving on it,
     * and the client cannot work that out from the alert alone.
     */
    public static FleetAlertResponse forDocument(VehicleDocument document, Driver holder,
                                                 LocalDate today) {
        Vehicle vehicle = document.getVehicle();
        LocalDate expiry = document.getExpiryDate();
        return new FleetAlertResponse(
                severityOf(expiry, today) == AlertSeverity.CRITICAL
                        ? AlertType.DOCUMENT_EXPIRED : AlertType.DOCUMENT_EXPIRING,
                severityOf(expiry, today),
                vehicle.getId(),
                vehicle.getVehicleNumber(),
                holder == null ? null : holder.getId(),
                holder == null ? null : holder.getFullName(),
                document.getId(),
                document.getDocumentType().name(),
                expiry,
                daysBetween(today, expiry));
    }

    /** A driver's licence. {@code held} is the vehicle they are holding, or null. */
    public static FleetAlertResponse forLicence(Driver driver, Vehicle held, LocalDate today) {
        LocalDate expiry = driver.getLicenceExpiryDate();
        return new FleetAlertResponse(
                severityOf(expiry, today) == AlertSeverity.CRITICAL
                        ? AlertType.LICENCE_EXPIRED : AlertType.LICENCE_EXPIRING,
                severityOf(expiry, today),
                held == null ? null : held.getId(),
                held == null ? null : held.getVehicleNumber(),
                driver.getId(),
                driver.getFullName(),
                null,
                null,
                expiry,
                daysBetween(today, expiry));
    }

    /** A service that is due or overdue. */
    public static FleetAlertResponse forMaintenance(MaintenanceRecord record, Driver holder,
                                                    LocalDate today) {
        Vehicle vehicle = record.getVehicle();
        LocalDate due = record.getNextServiceDate();
        return new FleetAlertResponse(
                severityOf(due, today) == AlertSeverity.CRITICAL
                        ? AlertType.MAINTENANCE_OVERDUE : AlertType.MAINTENANCE_DUE,
                severityOf(due, today),
                vehicle.getId(),
                vehicle.getVehicleNumber(),
                holder == null ? null : holder.getId(),
                holder == null ? null : holder.getFullName(),
                record.getId(),
                record.getMaintenanceType().name(),
                due,
                daysBetween(today, due));
    }

    /**
     * Past is critical, ahead is a warning. The same boundary
     * {@code DocumentExpiryStatus} uses: the due date itself is still today's
     * business, not yesterday's failure.
     */
    private static AlertSeverity severityOf(LocalDate date, LocalDate today) {
        return date.isBefore(today) ? AlertSeverity.CRITICAL : AlertSeverity.WARNING;
    }

    private static long daysBetween(LocalDate today, LocalDate date) {
        return ChronoUnit.DAYS.between(today, date);
    }
}
