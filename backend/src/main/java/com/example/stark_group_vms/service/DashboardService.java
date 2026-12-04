package com.example.stark_group_vms.service;

import com.example.stark_group_vms.config.DocumentProperties;
import com.example.stark_group_vms.dto.DashboardSummaryResponse;
import com.example.stark_group_vms.dto.DashboardSummaryResponse.DocumentSummary;
import com.example.stark_group_vms.dto.DashboardSummaryResponse.DriverSummary;
import com.example.stark_group_vms.dto.DashboardSummaryResponse.LicenceSummary;
import com.example.stark_group_vms.dto.DashboardSummaryResponse.MaintenanceSummary;
import com.example.stark_group_vms.dto.DashboardSummaryResponse.VehicleSummary;
import com.example.stark_group_vms.entity.MaintenanceRecord;
import com.example.stark_group_vms.enums.DriverStatus;
import com.example.stark_group_vms.enums.VehicleStatus;
import com.example.stark_group_vms.repository.DriverRepository;
import com.example.stark_group_vms.repository.MaintenanceRecordRepository;
import com.example.stark_group_vms.repository.VehicleDocumentRepository;
import com.example.stark_group_vms.repository.VehicleRepository;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.time.LocalDate;

/**
 * Counts the fleet. Every figure is a count or a sum run against the real tables
 * when the request arrives - there is no seeded data, no cached total and no
 * stored summary that could drift away from the rows it describes.
 */
@Service
public class DashboardService {

    /** The window for "recent" spend. The due-soon window is MaintenanceService's. */
    private static final int ACTIVITY_WINDOW_DAYS = 30;

    private final VehicleRepository vehicleRepository;
    private final DriverRepository driverRepository;
    private final VehicleDocumentRepository documentRepository;
    private final MaintenanceRecordRepository maintenanceRepository;
    private final MaintenanceService maintenanceService;
    private final DocumentProperties documentProperties;

    public DashboardService(VehicleRepository vehicleRepository,
                            DriverRepository driverRepository,
                            VehicleDocumentRepository documentRepository,
                            MaintenanceRecordRepository maintenanceRepository,
                            MaintenanceService maintenanceService,
                            DocumentProperties documentProperties) {
        this.vehicleRepository = vehicleRepository;
        this.driverRepository = driverRepository;
        this.documentRepository = documentRepository;
        this.maintenanceRepository = maintenanceRepository;
        this.maintenanceService = maintenanceService;
        this.documentProperties = documentProperties;
    }

    @Transactional(readOnly = true)
    public DashboardSummaryResponse getSummary() {
        // Read once so every section of one response describes the same day.
        LocalDate today = LocalDate.now();
        return new DashboardSummaryResponse(
                today,
                vehicleSummary(),
                driverSummary(today),
                documentSummary(today),
                maintenanceSummary(today));
    }

    private VehicleSummary vehicleSummary() {
        long available = vehicleRepository.countByStatus(VehicleStatus.AVAILABLE);
        long inUse = vehicleRepository.countByStatus(VehicleStatus.IN_USE);
        return new VehicleSummary(
                vehicleRepository.count(),
                available + inUse,
                available,
                inUse,
                vehicleRepository.countByStatus(VehicleStatus.MAINTENANCE),
                vehicleRepository.countByStatus(VehicleStatus.INACTIVE),
                vehicleRepository.countByDriverIsNotNull(),
                vehicleRepository.countByDriverIsNull());
    }

    private DriverSummary driverSummary(LocalDate today) {
        // A driver is assigned when a vehicle points at them, so the count comes
        // from the vehicles rather than from a flag on the driver that could age.
        long assigned = vehicleRepository.countByDriverIsNotNull();
        long total = driverRepository.count();
        return new DriverSummary(
                total,
                driverRepository.countByStatus(DriverStatus.ACTIVE),
                driverRepository.countByStatus(DriverStatus.ON_LEAVE),
                driverRepository.countByStatus(DriverStatus.SUSPENDED),
                driverRepository.countByStatus(DriverStatus.INACTIVE),
                assigned,
                total - assigned,
                licenceSummary(today));
    }

    /**
     * Licences are counted with the same window and the same boundaries a single
     * driver's licence is judged against, so these figures and
     * {@code GET /api/drivers?licenceExpiryStatus=...} cannot disagree.
     */
    private LicenceSummary licenceSummary(LocalDate today) {
        int warningDays = documentProperties.getExpiryWarningDays();
        LocalDate warnUntil = today.plusDays(warningDays);
        return new LicenceSummary(
                driverRepository.countByLicenceExpiryDateBefore(today),
                driverRepository.countByLicenceExpiryDateBetween(today, warnUntil),
                driverRepository.countByLicenceExpiryDateAfter(warnUntil),
                driverRepository.countByLicenceExpiryDateIsNull(),
                warningDays);
    }

    private DocumentSummary documentSummary(LocalDate today) {
        int warningDays = documentProperties.getExpiryWarningDays();
        LocalDate warnUntil = today.plusDays(warningDays);
        // Every count here is restricted to current papers; see DocumentSummary.
        return new DocumentSummary(
                documentRepository.countBySupersededByIsNull(),
                documentRepository.countBySupersededByIsNullAndExpiryDateBefore(today),
                // Inclusive at both ends, matching DocumentExpiryStatus: the expiry
                // date is the last valid day and the window's last day still counts.
                documentRepository.countBySupersededByIsNullAndExpiryDateBetween(today, warnUntil),
                documentRepository.countBySupersededByIsNullAndExpiryDateAfter(warnUntil),
                documentRepository.countBySupersededByIsNullAndExpiryDateIsNull(),
                documentRepository.countBySupersededByIsNotNull(),
                warningDays);
    }

    private MaintenanceSummary maintenanceSummary(LocalDate today) {
        LocalDate since = today.minusDays(ACTIVITY_WINDOW_DAYS);
        LocalDate dueUntil = today.plusDays(MaintenanceService.DUE_SOON_WINDOW_DAYS);
        // Counted from the same list the alerts feed reports, so the figure and the
        // feed agree: one plan per vehicle, from its most recent service, and the
        // overdue ones dropped because this field says "next 30 days".
        long dueSoon = maintenanceService.dueBy(dueUntil).stream()
                .filter(record -> !record.getNextServiceDate().isBefore(today))
                .count();
        return new MaintenanceSummary(
                maintenanceRepository.count(),
                maintenanceRepository.sumCost(),
                maintenanceRepository.countByServiceDateGreaterThanEqual(since),
                maintenanceRepository.sumCostSince(since),
                maintenanceRepository.findTopByOrderByServiceDateDesc()
                        .map(MaintenanceRecord::getServiceDate)
                        .orElse(null),
                dueSoon);
    }
}
