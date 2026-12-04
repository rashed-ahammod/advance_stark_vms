package com.example.stark_group_vms.service;

import com.example.stark_group_vms.config.DocumentProperties;
import com.example.stark_group_vms.dto.VehicleOverviewResponse;
import com.example.stark_group_vms.entity.Driver;
import com.example.stark_group_vms.entity.DriverAssignment;
import com.example.stark_group_vms.entity.MaintenanceRecord;
import com.example.stark_group_vms.entity.Vehicle;
import com.example.stark_group_vms.entity.VehicleDocument;
import com.example.stark_group_vms.enums.DocumentExpiryStatus;
import com.example.stark_group_vms.enums.DocumentType;
import com.example.stark_group_vms.enums.MaintenanceType;
import com.example.stark_group_vms.enums.VehicleStatus;
import com.example.stark_group_vms.exception.ResourceNotFoundException;
import com.example.stark_group_vms.repository.DriverAssignmentRepository;
import com.example.stark_group_vms.repository.MaintenanceRecordRepository;
import com.example.stark_group_vms.repository.VehicleDocumentRepository;
import com.example.stark_group_vms.repository.VehicleRepository;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.test.util.ReflectionTestUtils;

import java.math.BigDecimal;
import java.time.LocalDate;
import java.time.LocalDateTime;
import java.util.List;
import java.util.Optional;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertNull;
import static org.junit.jupiter.api.Assertions.assertThrows;
import static org.junit.jupiter.api.Assertions.assertTrue;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.anyLong;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.when;

/**
 * What the overview adds up, and - more important - that it adds it up with the
 * same rules the dedicated endpoints use.
 */
class VehicleOverviewServiceTest {

    private VehicleRepository vehicleRepository;
    private VehicleDocumentRepository documentRepository;
    private MaintenanceRecordRepository maintenanceRepository;
    private DriverAssignmentRepository assignmentRepository;
    private AlertService alertService;
    private VehicleOverviewService service;

    private Vehicle vehicle;
    private final LocalDate today = LocalDate.now();

    @BeforeEach
    void setUp() {
        vehicleRepository = mock(VehicleRepository.class);
        documentRepository = mock(VehicleDocumentRepository.class);
        maintenanceRepository = mock(MaintenanceRecordRepository.class);
        assignmentRepository = mock(DriverAssignmentRepository.class);
        alertService = mock(AlertService.class);

        DocumentProperties documentProperties = new DocumentProperties();
        documentProperties.setExpiryWarningDays(30);

        service = new VehicleOverviewService(vehicleRepository, documentRepository,
                maintenanceRepository, assignmentRepository, alertService, documentProperties);

        vehicle = new Vehicle();
        vehicle.setId(1L);
        vehicle.setVehicleNumber("DHA-METRO-GA-12-3456");
        vehicle.setStatus(VehicleStatus.AVAILABLE);
        when(vehicleRepository.findById(1L)).thenReturn(Optional.of(vehicle));

        when(documentRepository.findByVehicleIdAndSupersededByIsNull(1L)).thenReturn(List.of());
        when(documentRepository.countByVehicleIdAndSupersededByIsNotNull(1L)).thenReturn(0L);
        when(maintenanceRepository.countByVehicleId(1L)).thenReturn(0L);
        when(maintenanceRepository.sumCostForVehicle(1L)).thenReturn(BigDecimal.ZERO);
        when(maintenanceRepository.findTopByVehicleIdOrderByServiceDateDescIdDesc(1L))
                .thenReturn(Optional.empty());
        when(assignmentRepository.countByVehicleId(1L)).thenReturn(0L);
        when(assignmentRepository.findByVehicleIdAndReleasedAtIsNull(1L))
                .thenReturn(Optional.empty());
        when(alertService.getAlertsForVehicle(anyLong())).thenReturn(List.of());
    }

    private VehicleDocument document(long id, DocumentType type, LocalDate expiry) {
        VehicleDocument document = new VehicleDocument();
        document.setId(id);
        document.setVehicle(vehicle);
        document.setDocumentType(type);
        document.setExpiryDate(expiry);
        return document;
    }

    private MaintenanceRecord record(long id, LocalDate serviceDate, LocalDate nextService,
                                     String cost) {
        MaintenanceRecord record = new MaintenanceRecord();
        record.setId(id);
        record.setVehicle(vehicle);
        record.setMaintenanceType(MaintenanceType.ROUTINE_SERVICE);
        record.setServiceDate(serviceDate);
        record.setNextServiceDate(nextService);
        record.setCost(new BigDecimal(cost));
        return record;
    }

    @Test
    void anUnknownVehicleIsNotFound() {
        when(vehicleRepository.findById(9L)).thenReturn(Optional.empty());

        assertEquals("Vehicle not found with id: 9",
                assertThrows(ResourceNotFoundException.class,
                        () -> service.getOverview(9L)).getMessage());
    }

    @Test
    void aBareVehicleReportsItselfAndNothingElse() {
        VehicleOverviewResponse overview = service.getOverview(1L);

        assertEquals(today, overview.asOf());
        assertEquals("DHA-METRO-GA-12-3456", overview.vehicle().vehicleNumber());
        assertNull(overview.driver());
        assertEquals(0, overview.documents().total());
        assertNull(overview.documents().nextToExpire());
        assertEquals(0, overview.maintenance().totalRecords());
        assertNull(overview.maintenance().lastService());
        assertNull(overview.maintenance().nextServiceDate());
        assertNull(overview.maintenance().daysUntilNextService());
        assertEquals(0, overview.assignments().total());
        assertNull(overview.assignments().current());
        assertTrue(overview.alerts().isEmpty());
    }

    /** The driver comes back whole, licence status and all, not just a name. */
    @Test
    void theAssignedDriverIsReportedWithTheirLicenceStatus() {
        Driver rahim = new Driver();
        rahim.setId(7L);
        rahim.setFullName("Rahim Uddin");
        rahim.setLicenceExpiryDate(today.plusDays(10));
        vehicle.setDriver(rahim);

        VehicleOverviewResponse overview = service.getOverview(1L);

        assertEquals(7L, overview.driver().id());
        assertEquals(DocumentExpiryStatus.EXPIRING_SOON, overview.driver().licenceExpiryStatus());
        assertEquals(10L, overview.driver().daysUntilLicenceExpiry());
    }

    /**
     * The buckets are the whole of the current set, and each paper is classified by
     * the same rule its own status comes from.
     */
    @Test
    void theDocumentBucketsAddUpToTheCurrentSet() {
        when(documentRepository.findByVehicleIdAndSupersededByIsNull(1L)).thenReturn(List.of(
                document(5L, DocumentType.INSURANCE, today.minusDays(10)),
                document(6L, DocumentType.TAX_TOKEN, today.plusDays(14)),
                document(7L, DocumentType.FITNESS_CERTIFICATE, today.plusDays(200)),
                document(8L, DocumentType.OTHER, null)));
        when(documentRepository.countByVehicleIdAndSupersededByIsNotNull(1L)).thenReturn(3L);

        VehicleOverviewResponse.DocumentOverview documents = service.getOverview(1L).documents();

        assertEquals(4, documents.total());
        assertEquals(1, documents.expired());
        assertEquals(1, documents.expiringSoon());
        assertEquals(1, documents.valid());
        assertEquals(1, documents.noExpiry());
        assertEquals(documents.total(), documents.expired() + documents.expiringSoon()
                + documents.valid() + documents.noExpiry());
        // The archive is counted but is not part of the total, as on the dashboard.
        assertEquals(3, documents.archived());
        assertEquals(30, documents.warningDays());
    }

    /** A paper that lapsed last month is more urgent than one lapsing next week. */
    @Test
    void nextToExpireIsTheSoonestDateIncludingOnesAlreadyPassed() {
        when(documentRepository.findByVehicleIdAndSupersededByIsNull(1L)).thenReturn(List.of(
                document(6L, DocumentType.TAX_TOKEN, today.plusDays(3)),
                document(5L, DocumentType.INSURANCE, today.minusDays(30)),
                document(8L, DocumentType.OTHER, null)));

        VehicleOverviewResponse.DocumentOverview documents = service.getOverview(1L).documents();

        assertEquals(5L, documents.nextToExpire().id());
        assertEquals(DocumentExpiryStatus.EXPIRED, documents.nextToExpire().expiryStatus());
    }

    /** A vehicle whose papers have no dates has nothing to put at the top. */
    @Test
    void nextToExpireIsNullWhenNoPaperHasADate() {
        when(documentRepository.findByVehicleIdAndSupersededByIsNull(1L))
                .thenReturn(List.of(document(8L, DocumentType.OTHER, null)));

        assertNull(service.getOverview(1L).documents().nextToExpire());
    }

    /**
     * The plan from the latest service, not from every record - an older plan was
     * superseded by the service that came after it.
     */
    @Test
    void theNextServiceComesFromTheLatestRecordOnly() {
        when(maintenanceRepository.findTopByVehicleIdOrderByServiceDateDescIdDesc(1L))
                .thenReturn(Optional.of(record(12L, today.minusDays(5), today.plusDays(25),
                        "3000.00")));
        when(maintenanceRepository.countByVehicleId(1L)).thenReturn(4L);
        when(maintenanceRepository.sumCostForVehicle(1L)).thenReturn(new BigDecimal("18500.50"));

        VehicleOverviewResponse.MaintenanceOverview maintenance =
                service.getOverview(1L).maintenance();

        assertEquals(4, maintenance.totalRecords());
        assertEquals(new BigDecimal("18500.50"), maintenance.totalCost());
        assertEquals(12L, maintenance.lastService().id());
        assertEquals(today.plusDays(25), maintenance.nextServiceDate());
        assertEquals(25L, maintenance.daysUntilNextService());
    }

    /** Negative days are how a screen says "overdue" from the same field. */
    @Test
    void anOverdueServiceCountsDownPastZero() {
        when(maintenanceRepository.findTopByVehicleIdOrderByServiceDateDescIdDesc(1L))
                .thenReturn(Optional.of(record(12L, today.minusDays(100), today.minusDays(40),
                        "3000.00")));

        assertEquals(-40L, service.getOverview(1L).maintenance().daysUntilNextService());
    }

    /** A service with no plan leaves the next date null rather than inventing one. */
    @Test
    void aServiceWithNoPlanLeavesTheNextDateNull() {
        when(maintenanceRepository.findTopByVehicleIdOrderByServiceDateDescIdDesc(1L))
                .thenReturn(Optional.of(record(12L, today.minusDays(5), null, "3000.00")));

        VehicleOverviewResponse.MaintenanceOverview maintenance =
                service.getOverview(1L).maintenance();

        assertEquals(12L, maintenance.lastService().id());
        assertNull(maintenance.nextServiceDate());
        assertNull(maintenance.daysUntilNextService());
    }

    @Test
    void theCurrentSpellIsReportedWithTheHistoryCount() {
        Driver rahim = new Driver();
        rahim.setId(7L);
        rahim.setFullName("Rahim Uddin");
        DriverAssignment spell = new DriverAssignment();
        spell.setVehicle(vehicle);
        spell.setDriver(rahim);
        spell.setDriverName("Rahim Uddin");
        // Written by @CreationTimestamp on save and deliberately without a setter,
        // so a test that needs a spell of a known age sets it the only way left.
        ReflectionTestUtils.setField(spell, "assignedAt", LocalDateTime.now().minusDays(6));
        when(assignmentRepository.countByVehicleId(1L)).thenReturn(3L);
        when(assignmentRepository.findByVehicleIdAndReleasedAtIsNull(1L))
                .thenReturn(Optional.of(spell));

        VehicleOverviewResponse.AssignmentOverview assignments =
                service.getOverview(1L).assignments();

        assertEquals(3, assignments.total());
        assertEquals("Rahim Uddin", assignments.current().driverName());
        assertTrue(assignments.current().active());
        assertEquals(6L, assignments.current().days());
    }

    /**
     * The alerts are the feed's, not a second opinion. If this ever stops being
     * delegated, the overview can start disagreeing with the dashboard about the
     * same vehicle.
     */
    @Test
    void theAlertsComeFromTheFeedItself() {
        service.getOverview(1L);

        org.mockito.Mockito.verify(alertService).getAlertsForVehicle(1L);
        org.mockito.Mockito.verifyNoMoreInteractions(alertService);
    }

    /** One date for the whole response; nothing is re-read halfway through. */
    @Test
    void everySectionIsJudgedAgainstOneDate() {
        Driver rahim = new Driver();
        rahim.setId(7L);
        rahim.setFullName("Rahim Uddin");
        rahim.setLicenceExpiryDate(today.plusDays(5));
        vehicle.setDriver(rahim);
        when(documentRepository.findByVehicleIdAndSupersededByIsNull(1L))
                .thenReturn(List.of(document(5L, DocumentType.INSURANCE, today.plusDays(5))));
        when(maintenanceRepository.findTopByVehicleIdOrderByServiceDateDescIdDesc(1L))
                .thenReturn(Optional.of(record(12L, today.minusDays(1), today.plusDays(5),
                        "100.00")));

        VehicleOverviewResponse overview = service.getOverview(1L);

        assertEquals(overview.asOf(), today);
        assertEquals(5L, overview.driver().daysUntilLicenceExpiry());
        assertEquals(5L, overview.documents().nextToExpire().daysUntilExpiry());
        assertEquals(5L, overview.maintenance().daysUntilNextService());
    }

    /** The configured window reaches the overview's buckets and its documents. */
    @Test
    void aShorterWarningWindowIsUsedAndReported() {
        DocumentProperties sevenDays = new DocumentProperties();
        sevenDays.setExpiryWarningDays(7);
        VehicleOverviewService shortWindow = new VehicleOverviewService(vehicleRepository,
                documentRepository, maintenanceRepository, assignmentRepository, alertService,
                sevenDays);
        when(documentRepository.findByVehicleIdAndSupersededByIsNull(1L))
                .thenReturn(List.of(document(5L, DocumentType.INSURANCE, today.plusDays(14))));

        VehicleOverviewResponse.DocumentOverview documents =
                shortWindow.getOverview(1L).documents();

        assertEquals(7, documents.warningDays());
        // 14 days out is beyond a 7-day window, so it is valid rather than expiring.
        assertEquals(1, documents.valid());
        assertEquals(0, documents.expiringSoon());
        assertEquals(DocumentExpiryStatus.VALID, documents.nextToExpire().expiryStatus());
    }
}
