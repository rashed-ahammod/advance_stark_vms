package com.example.stark_group_vms.service;

import com.example.stark_group_vms.config.DocumentProperties;
import com.example.stark_group_vms.dto.AlertFilter;
import com.example.stark_group_vms.dto.FleetAlertResponse;
import com.example.stark_group_vms.entity.Driver;
import com.example.stark_group_vms.entity.MaintenanceRecord;
import com.example.stark_group_vms.entity.Vehicle;
import com.example.stark_group_vms.entity.VehicleDocument;
import com.example.stark_group_vms.repository.DriverRepository;
import com.example.stark_group_vms.repository.VehicleDocumentRepository;
import com.example.stark_group_vms.repository.VehicleRepository;
import org.springframework.data.domain.Page;
import org.springframework.data.domain.PageImpl;
import org.springframework.data.domain.PageRequest;
import org.springframework.data.domain.Pageable;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.time.LocalDate;
import java.util.ArrayList;
import java.util.Comparator;
import java.util.HashMap;
import java.util.List;
import java.util.Map;

/**
 * Everything in the fleet that needs attention, in one list.
 *
 * <p>The dashboard summary says how many papers have lapsed; this says which
 * ones. The two are built from the same queries and the same windows, so the
 * number on a badge and the length of the list behind it cannot disagree.
 *
 * <p>Assembled in memory from three queries, not from a stored table. An alert is
 * not a thing that happens and is recorded - it is a fact about today's date and
 * a stored date, and the moment it stops being true it must stop being reported.
 * A table of alerts would need something to go round deleting the ones that were
 * dealt with, and would be wrong between those runs.
 *
 * <p>A badge needs no extra endpoint: {@code ?severity=CRITICAL&size=1} returns
 * the number in {@code totalElements}.
 */
@Service
public class AlertService {

    /** The feed is a list like any other, so it is paged like any other. */
    public static final int MAX_PAGE_SIZE = 100;

    private final VehicleDocumentRepository documentRepository;
    private final DriverRepository driverRepository;
    private final VehicleRepository vehicleRepository;
    private final MaintenanceService maintenanceService;
    private final DocumentProperties documentProperties;

    public AlertService(VehicleDocumentRepository documentRepository,
                        DriverRepository driverRepository,
                        VehicleRepository vehicleRepository,
                        MaintenanceService maintenanceService,
                        DocumentProperties documentProperties) {
        this.documentRepository = documentRepository;
        this.driverRepository = driverRepository;
        this.vehicleRepository = vehicleRepository;
        this.maintenanceService = maintenanceService;
        this.documentProperties = documentProperties;
    }

    @Transactional(readOnly = true)
    public Page<FleetAlertResponse> getAlerts(int page, int size, AlertFilter filter) {
        if (page < 0) {
            throw new IllegalArgumentException("Page index must not be less than zero");
        }
        if (size < 1) {
            throw new IllegalArgumentException("Page size must not be less than one");
        }
        if (size > MAX_PAGE_SIZE) {
            throw new IllegalArgumentException(
                    "Page size must not be greater than " + MAX_PAGE_SIZE);
        }

        // One date for the whole response: a feed where half the rows were judged
        // against yesterday would be unexplainable.
        LocalDate today = LocalDate.now();
        List<FleetAlertResponse> alerts = collect(today).stream()
                .filter(alert -> filter == null || filter.severity() == null
                        || alert.severity() == filter.severity())
                .filter(alert -> filter == null || filter.type() == null
                        || alert.type() == filter.type())
                .sorted(ORDER)
                .toList();

        // Paged after sorting and filtering, because the order is the point of the
        // feed: page 1 must hold the most urgent alerts in the fleet, not the first
        // ones a database happened to return.
        Pageable pageable = PageRequest.of(page, size);
        int from = Math.min((int) pageable.getOffset(), alerts.size());
        int to = Math.min(from + size, alerts.size());
        return new PageImpl<>(alerts.subList(from, to), pageable, alerts.size());
    }

    /**
     * One vehicle's share of the feed, worst first: its papers, its services, and
     * the licence of whoever is holding it.
     *
     * <p>The feed is assembled for the whole fleet and then narrowed, rather than
     * queried for one vehicle. That costs three fleet-wide date comparisons for a
     * single vehicle's screen, and buys the only thing that matters here: there is
     * one definition of an alert. A second, vehicle-scoped assembly is where the
     * overview would quietly start disagreeing with the feed - over an archived
     * paper, a superseded service plan, or the driver's licence, which belongs to
     * the driver but is the vehicle's problem.
     */
    @Transactional(readOnly = true)
    public List<FleetAlertResponse> getAlertsForVehicle(Long vehicleId) {
        return collect(LocalDate.now()).stream()
                .filter(alert -> vehicleId.equals(alert.vehicleId()))
                .sorted(ORDER)
                .toList();
    }

    /**
     * Worst first, then soonest. {@code severity} leads because an expired paper
     * is a different kind of problem from one expiring next week; within a
     * severity the oldest date is the one that has been waiting longest. The id is
     * the tie-break, so two alerts on the same date keep a stable order between
     * requests - without it, paging could show the same alert twice.
     */
    private static final Comparator<FleetAlertResponse> ORDER = Comparator
            .comparing(FleetAlertResponse::severity)
            .thenComparing(FleetAlertResponse::dueDate)
            .thenComparing(FleetAlertResponse::type)
            .thenComparing(alert -> alert.referenceId() == null ? 0L : alert.referenceId())
            .thenComparing(alert -> alert.driverId() == null ? 0L : alert.driverId())
            .thenComparing(alert -> alert.vehicleId() == null ? 0L : alert.vehicleId());

    private List<FleetAlertResponse> collect(LocalDate today) {
        LocalDate paperworkUntil = today.plusDays(documentProperties.getExpiryWarningDays());
        LocalDate serviceUntil = today.plusDays(MaintenanceService.DUE_SOON_WINDOW_DAYS);

        // Who is holding what, in one query, so naming the driver on a vehicle's
        // alert - and the vehicle on a driver's - costs nothing per alert.
        Map<Long, Driver> holderByVehicle = new HashMap<>();
        Map<Long, Vehicle> heldByDriver = new HashMap<>();
        for (Vehicle vehicle : vehicleRepository.findByDriverIsNotNull()) {
            holderByVehicle.put(vehicle.getId(), vehicle.getDriver());
            heldByDriver.put(vehicle.getDriver().getId(), vehicle);
        }

        List<FleetAlertResponse> alerts = new ArrayList<>();

        // Current papers only. A renewed paper did expire, but it is not a problem
        // any more, and an alert nobody can clear is an alert everybody learns to
        // ignore.
        for (VehicleDocument document : documentRepository
                .findBySupersededByIsNullAndExpiryDateIsNotNullAndExpiryDateLessThanEqual(
                        paperworkUntil)) {
            alerts.add(FleetAlertResponse.forDocument(document,
                    holderByVehicle.get(document.getVehicle().getId()), today));
        }

        // A licence is a dated paper like any other and uses the same window. A
        // lapsed licence is reported whoever the driver is; when they are holding a
        // vehicle, the alert names it, because then the fleet has a vehicle on the
        // road with no valid licence behind the wheel.
        for (Driver driver : driverRepository
                .findByLicenceExpiryDateIsNotNullAndLicenceExpiryDateLessThanEqual(
                        paperworkUntil)) {
            alerts.add(FleetAlertResponse.forLicence(driver, heldByDriver.get(driver.getId()),
                    today));
        }

        // Only the plan from each vehicle's most recent service; see
        // MaintenanceService.dueBy.
        for (MaintenanceRecord record : maintenanceService.dueBy(serviceUntil)) {
            alerts.add(FleetAlertResponse.forMaintenance(record,
                    holderByVehicle.get(record.getVehicle().getId()), today));
        }

        return alerts;
    }
}
