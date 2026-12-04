package com.example.stark_group_vms.service;

import com.example.stark_group_vms.config.DocumentProperties;
import com.example.stark_group_vms.dto.DriverAssignmentResponse;
import com.example.stark_group_vms.dto.DriverResponse;
import com.example.stark_group_vms.dto.MaintenanceRecordResponse;
import com.example.stark_group_vms.dto.VehicleDocumentResponse;
import com.example.stark_group_vms.dto.VehicleOverviewResponse;
import com.example.stark_group_vms.dto.VehicleOverviewResponse.AssignmentOverview;
import com.example.stark_group_vms.dto.VehicleOverviewResponse.DocumentOverview;
import com.example.stark_group_vms.dto.VehicleOverviewResponse.MaintenanceOverview;
import com.example.stark_group_vms.dto.VehicleResponse;
import com.example.stark_group_vms.entity.Driver;
import com.example.stark_group_vms.entity.MaintenanceRecord;
import com.example.stark_group_vms.entity.Vehicle;
import com.example.stark_group_vms.entity.VehicleDocument;
import com.example.stark_group_vms.enums.DocumentExpiryStatus;
import com.example.stark_group_vms.exception.ResourceNotFoundException;
import com.example.stark_group_vms.repository.DriverAssignmentRepository;
import com.example.stark_group_vms.repository.MaintenanceRecordRepository;
import com.example.stark_group_vms.repository.VehicleDocumentRepository;
import com.example.stark_group_vms.repository.VehicleRepository;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.time.LocalDate;
import java.time.LocalDateTime;
import java.time.temporal.ChronoUnit;
import java.util.Comparator;
import java.util.List;
import java.util.Optional;

/**
 * Assembles one vehicle's whole screen.
 *
 * <p>Its own service rather than another method on {@code VehicleService},
 * because it reads from four repositories and the alerts feed and writes nothing:
 * mixing that into the service that owns the vehicle's write rules would hide
 * them.
 *
 * <p>Nothing here decides anything. Every figure is produced by the same code the
 * dedicated endpoint uses - the document's own status rule, the alert feed's own
 * definition of an alert, the same response records - so the overview cannot
 * disagree with the endpoints it summarises. That is the whole design: this is a
 * saved round trip, not a second opinion.
 */
@Service
public class VehicleOverviewService {

    private final VehicleRepository vehicleRepository;
    private final VehicleDocumentRepository documentRepository;
    private final MaintenanceRecordRepository maintenanceRepository;
    private final DriverAssignmentRepository assignmentRepository;
    private final AlertService alertService;
    private final DocumentProperties documentProperties;

    public VehicleOverviewService(VehicleRepository vehicleRepository,
                                  VehicleDocumentRepository documentRepository,
                                  MaintenanceRecordRepository maintenanceRepository,
                                  DriverAssignmentRepository assignmentRepository,
                                  AlertService alertService,
                                  DocumentProperties documentProperties) {
        this.vehicleRepository = vehicleRepository;
        this.documentRepository = documentRepository;
        this.maintenanceRepository = maintenanceRepository;
        this.assignmentRepository = assignmentRepository;
        this.alertService = alertService;
        this.documentProperties = documentProperties;
    }

    @Transactional(readOnly = true)
    public VehicleOverviewResponse getOverview(Long vehicleId) {
        Vehicle vehicle = vehicleRepository.findById(vehicleId)
                .orElseThrow(() -> new ResourceNotFoundException(
                        "Vehicle not found with id: " + vehicleId));

        // Read once, so the driver's licence, the papers and the services in one
        // response are all judged against the same day.
        LocalDate today = LocalDate.now();
        LocalDateTime now = LocalDateTime.now();
        int warningDays = documentProperties.getExpiryWarningDays();

        Driver driver = vehicle.getDriver();
        return new VehicleOverviewResponse(
                today,
                VehicleResponse.from(vehicle),
                driver == null ? null : DriverResponse.from(driver, today, warningDays),
                documents(vehicleId, today, warningDays),
                maintenance(vehicleId, today),
                assignments(vehicleId, now),
                alertService.getAlertsForVehicle(vehicleId));
    }

    private DocumentOverview documents(Long vehicleId, LocalDate today, int warningDays) {
        List<VehicleDocument> current =
                documentRepository.findByVehicleIdAndSupersededByIsNull(vehicleId);

        long expired = 0;
        long expiringSoon = 0;
        long valid = 0;
        long noExpiry = 0;
        for (VehicleDocument document : current) {
            // Classified by the same rule the document's own status comes from, so
            // the buckets here and the status on each paper cannot disagree.
            switch (DocumentExpiryStatus.of(document.getExpiryDate(), today, warningDays)) {
                case EXPIRED -> expired++;
                case EXPIRING_SOON -> expiringSoon++;
                case VALID -> valid++;
                case NO_EXPIRY -> noExpiry++;
            }
        }

        // The soonest to lapse, expired ones included: a paper that lapsed last
        // month is more urgent than one lapsing next week, and a screen shows one
        // line. Id breaks a tie so the same paper is named between requests.
        VehicleDocumentResponse nextToExpire = current.stream()
                .filter(document -> document.getExpiryDate() != null)
                .min(Comparator.comparing(VehicleDocument::getExpiryDate)
                        .thenComparing(VehicleDocument::getId))
                .map(document -> VehicleDocumentResponse.from(document, today, warningDays))
                .orElse(null);

        return new DocumentOverview(
                current.size(),
                expired,
                expiringSoon,
                valid,
                noExpiry,
                documentRepository.countByVehicleIdAndSupersededByIsNotNull(vehicleId),
                warningDays,
                nextToExpire);
    }

    private MaintenanceOverview maintenance(Long vehicleId, LocalDate today) {
        Optional<MaintenanceRecord> latest = maintenanceRepository
                .findTopByVehicleIdOrderByServiceDateDescIdDesc(vehicleId);

        // Only the latest record's plan, for the reason set out in
        // MaintenanceService.dueBy: an older plan was superseded by the service
        // that came after it.
        LocalDate nextServiceDate = latest.map(MaintenanceRecord::getNextServiceDate).orElse(null);

        return new MaintenanceOverview(
                maintenanceRepository.countByVehicleId(vehicleId),
                maintenanceRepository.sumCostForVehicle(vehicleId),
                latest.map(MaintenanceRecordResponse::from).orElse(null),
                nextServiceDate,
                nextServiceDate == null ? null : ChronoUnit.DAYS.between(today, nextServiceDate));
    }

    private AssignmentOverview assignments(Long vehicleId, LocalDateTime now) {
        return new AssignmentOverview(
                assignmentRepository.countByVehicleId(vehicleId),
                assignmentRepository.findByVehicleIdAndReleasedAtIsNull(vehicleId)
                        .map(assignment -> DriverAssignmentResponse.from(assignment, now))
                        .orElse(null));
    }
}
