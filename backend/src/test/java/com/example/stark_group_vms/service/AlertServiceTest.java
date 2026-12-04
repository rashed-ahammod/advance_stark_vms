package com.example.stark_group_vms.service;

import com.example.stark_group_vms.config.DocumentProperties;
import com.example.stark_group_vms.dto.AlertFilter;
import com.example.stark_group_vms.dto.FleetAlertResponse;
import com.example.stark_group_vms.entity.Driver;
import com.example.stark_group_vms.entity.MaintenanceRecord;
import com.example.stark_group_vms.entity.Vehicle;
import com.example.stark_group_vms.entity.VehicleDocument;
import com.example.stark_group_vms.enums.AlertSeverity;
import com.example.stark_group_vms.enums.AlertType;
import com.example.stark_group_vms.enums.DocumentType;
import com.example.stark_group_vms.enums.MaintenanceType;
import com.example.stark_group_vms.repository.DriverRepository;
import com.example.stark_group_vms.repository.VehicleDocumentRepository;
import com.example.stark_group_vms.repository.VehicleRepository;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.data.domain.Page;

import java.time.LocalDate;
import java.util.List;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertNull;
import static org.junit.jupiter.api.Assertions.assertThrows;
import static org.junit.jupiter.api.Assertions.assertTrue;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.when;

/**
 * The feed's rules: what counts as an alert, how urgent it is, and in what order.
 * All of it lives in the service - the controller sees a finished page.
 */
class AlertServiceTest {

    private VehicleDocumentRepository documentRepository;
    private DriverRepository driverRepository;
    private VehicleRepository vehicleRepository;
    private MaintenanceService maintenanceService;
    private AlertService alertService;

    private final LocalDate today = LocalDate.now();

    @BeforeEach
    void setUp() {
        documentRepository = mock(VehicleDocumentRepository.class);
        driverRepository = mock(DriverRepository.class);
        vehicleRepository = mock(VehicleRepository.class);
        maintenanceService = mock(MaintenanceService.class);

        DocumentProperties documentProperties = new DocumentProperties();
        documentProperties.setExpiryWarningDays(30);

        alertService = new AlertService(documentRepository, driverRepository, vehicleRepository,
                maintenanceService, documentProperties);

        // Nothing wrong anywhere, unless a test says otherwise.
        when(documentRepository
                .findBySupersededByIsNullAndExpiryDateIsNotNullAndExpiryDateLessThanEqual(any()))
                .thenReturn(List.of());
        when(driverRepository
                .findByLicenceExpiryDateIsNotNullAndLicenceExpiryDateLessThanEqual(any()))
                .thenReturn(List.of());
        when(vehicleRepository.findByDriverIsNotNull()).thenReturn(List.of());
        when(maintenanceService.dueBy(any())).thenReturn(List.of());
    }

    private Vehicle vehicle(long id, String number) {
        Vehicle vehicle = new Vehicle();
        vehicle.setId(id);
        vehicle.setVehicleNumber(number);
        return vehicle;
    }

    private Driver driver(long id, String name, LocalDate licenceExpiry) {
        Driver driver = new Driver();
        driver.setId(id);
        driver.setFullName(name);
        driver.setLicenceExpiryDate(licenceExpiry);
        return driver;
    }

    private VehicleDocument document(long id, Vehicle vehicle, DocumentType type,
                                     LocalDate expiry) {
        VehicleDocument document = new VehicleDocument();
        document.setId(id);
        document.setVehicle(vehicle);
        document.setDocumentType(type);
        document.setExpiryDate(expiry);
        return document;
    }

    private MaintenanceRecord record(long id, Vehicle vehicle, LocalDate nextService) {
        MaintenanceRecord record = new MaintenanceRecord();
        record.setId(id);
        record.setVehicle(vehicle);
        record.setMaintenanceType(MaintenanceType.ROUTINE_SERVICE);
        record.setNextServiceDate(nextService);
        return record;
    }

    private List<FleetAlertResponse> feed() {
        return alertService.getAlerts(0, 100, new AlertFilter(null, null)).getContent();
    }

    @Test
    void aFleetWithNothingWrongHasAnEmptyFeed() {
        Page<FleetAlertResponse> page = alertService.getAlerts(0, 10, new AlertFilter(null, null));

        assertTrue(page.getContent().isEmpty());
        assertEquals(0, page.getTotalElements());
    }

    @Test
    void aPassedExpiryIsCriticalAndAnApproachingOneIsAWarning() {
        Vehicle van = vehicle(1L, "DHA-METRO-GA-12-3456");
        when(documentRepository
                .findBySupersededByIsNullAndExpiryDateIsNotNullAndExpiryDateLessThanEqual(any()))
                .thenReturn(List.of(
                        document(5L, van, DocumentType.INSURANCE, today.minusDays(10)),
                        document(6L, van, DocumentType.FITNESS_CERTIFICATE, today.plusDays(14))));

        List<FleetAlertResponse> alerts = feed();

        assertEquals(AlertType.DOCUMENT_EXPIRED, alerts.get(0).type());
        assertEquals(AlertSeverity.CRITICAL, alerts.get(0).severity());
        assertEquals(-10, alerts.get(0).daysRemaining());
        assertEquals("INSURANCE", alerts.get(0).referenceType());
        assertEquals(5L, alerts.get(0).referenceId());
        assertEquals(1L, alerts.get(0).vehicleId());
        assertEquals("DHA-METRO-GA-12-3456", alerts.get(0).vehicleNumber());

        assertEquals(AlertType.DOCUMENT_EXPIRING, alerts.get(1).type());
        assertEquals(AlertSeverity.WARNING, alerts.get(1).severity());
        assertEquals(14, alerts.get(1).daysRemaining());
    }

    /**
     * The due date itself is today's business, not yesterday's failure - the same
     * boundary a document's own status is derived with.
     */
    @Test
    void theDueDateItselfIsStillOnlyAWarning() {
        when(driverRepository
                .findByLicenceExpiryDateIsNotNullAndLicenceExpiryDateLessThanEqual(any()))
                .thenReturn(List.of(driver(7L, "Rahim Uddin", today)));

        FleetAlertResponse alert = feed().get(0);

        assertEquals(AlertType.LICENCE_EXPIRING, alert.type());
        assertEquals(AlertSeverity.WARNING, alert.severity());
        assertEquals(0, alert.daysRemaining());
    }

    /**
     * A lapsed licence is paperwork until the driver is holding a vehicle, when it
     * means a vehicle is on the road with nobody licensed to drive it. The alert
     * names the vehicle so a screen can say which.
     */
    @Test
    void aLicenceAlertNamesTheVehicleTheDriverIsHolding() {
        Driver rahim = driver(7L, "Rahim Uddin", today.minusDays(3));
        Vehicle held = vehicle(1L, "DHA-METRO-GA-12-3456");
        held.setDriver(rahim);
        when(vehicleRepository.findByDriverIsNotNull()).thenReturn(List.of(held));
        when(driverRepository
                .findByLicenceExpiryDateIsNotNullAndLicenceExpiryDateLessThanEqual(any()))
                .thenReturn(List.of(rahim));

        FleetAlertResponse alert = feed().get(0);

        assertEquals(AlertType.LICENCE_EXPIRED, alert.type());
        assertEquals(7L, alert.driverId());
        assertEquals("Rahim Uddin", alert.driverName());
        assertEquals(1L, alert.vehicleId());
        assertEquals("DHA-METRO-GA-12-3456", alert.vehicleNumber());
        assertNull(alert.referenceId());
        assertNull(alert.referenceType());
    }

    /** A driver nobody has given a vehicle to still needs their licence renewed. */
    @Test
    void aLicenceAlertForADriverWithNoVehicleCarriesNoVehicle() {
        when(driverRepository
                .findByLicenceExpiryDateIsNotNullAndLicenceExpiryDateLessThanEqual(any()))
                .thenReturn(List.of(driver(7L, "Rahim Uddin", today.minusDays(3))));

        FleetAlertResponse alert = feed().get(0);

        assertNull(alert.vehicleId());
        assertNull(alert.vehicleNumber());
        assertEquals(7L, alert.driverId());
    }

    /** A document alert names whoever is driving on that paper, when anyone is. */
    @Test
    void aDocumentAlertNamesTheVehiclesDriver() {
        Driver rahim = driver(7L, "Rahim Uddin", null);
        Vehicle van = vehicle(1L, "DHA-METRO-GA-12-3456");
        van.setDriver(rahim);
        when(vehicleRepository.findByDriverIsNotNull()).thenReturn(List.of(van));
        when(documentRepository
                .findBySupersededByIsNullAndExpiryDateIsNotNullAndExpiryDateLessThanEqual(any()))
                .thenReturn(List.of(document(5L, van, DocumentType.TAX_TOKEN,
                        today.minusDays(1))));

        FleetAlertResponse alert = feed().get(0);

        assertEquals(7L, alert.driverId());
        assertEquals("Rahim Uddin", alert.driverName());
    }

    @Test
    void anOverdueServiceIsCriticalAndAnUpcomingOneIsAWarning() {
        Vehicle van = vehicle(1L, "DHA-METRO-GA-12-3456");
        when(maintenanceService.dueBy(any())).thenReturn(List.of(
                record(11L, van, today.minusDays(2)),
                record(12L, van, today.plusDays(9))));

        List<FleetAlertResponse> alerts = feed();

        assertEquals(AlertType.MAINTENANCE_OVERDUE, alerts.get(0).type());
        assertEquals(AlertSeverity.CRITICAL, alerts.get(0).severity());
        assertEquals("ROUTINE_SERVICE", alerts.get(0).referenceType());
        assertEquals(11L, alerts.get(0).referenceId());
        assertEquals(AlertType.MAINTENANCE_DUE, alerts.get(1).type());
    }

    /** The windows are read from the same places the dashboard reads them. */
    @Test
    void paperworkAndServicesUseTheirOwnConfiguredWindows() {
        DocumentProperties sevenDays = new DocumentProperties();
        sevenDays.setExpiryWarningDays(7);
        AlertService service = new AlertService(documentRepository, driverRepository,
                vehicleRepository, maintenanceService, sevenDays);

        service.getAlerts(0, 10, new AlertFilter(null, null));

        org.mockito.Mockito.verify(documentRepository)
                .findBySupersededByIsNullAndExpiryDateIsNotNullAndExpiryDateLessThanEqual(
                        today.plusDays(7));
        org.mockito.Mockito.verify(driverRepository)
                .findByLicenceExpiryDateIsNotNullAndLicenceExpiryDateLessThanEqual(
                        today.plusDays(7));
        org.mockito.Mockito.verify(maintenanceService)
                .dueBy(today.plusDays(MaintenanceService.DUE_SOON_WINDOW_DAYS));
    }

    /**
     * Worst first, then oldest. Page one of the feed has to hold the fleet's most
     * urgent problems whatever source they came from, which is why the sort happens
     * after the three queries are merged rather than inside any of them.
     */
    @Test
    void theFeedIsOrderedWorstFirstAcrossEverySource() {
        Vehicle van = vehicle(1L, "DHA-METRO-GA-12-3456");
        when(documentRepository
                .findBySupersededByIsNullAndExpiryDateIsNotNullAndExpiryDateLessThanEqual(any()))
                .thenReturn(List.of(document(5L, van, DocumentType.INSURANCE, today.plusDays(2))));
        when(driverRepository
                .findByLicenceExpiryDateIsNotNullAndLicenceExpiryDateLessThanEqual(any()))
                .thenReturn(List.of(driver(7L, "Rahim Uddin", today.minusDays(40))));
        when(maintenanceService.dueBy(any()))
                .thenReturn(List.of(record(11L, van, today.minusDays(1))));

        List<AlertType> order = feed().stream().map(FleetAlertResponse::type).toList();

        assertEquals(List.of(
                AlertType.LICENCE_EXPIRED,      // 40 days past
                AlertType.MAINTENANCE_OVERDUE,  // 1 day past
                AlertType.DOCUMENT_EXPIRING),   // 2 days ahead
                order);
    }

    @Test
    void theSeverityFilterNarrowsTheFeedAndItsTotal() {
        Vehicle van = vehicle(1L, "DHA-METRO-GA-12-3456");
        when(documentRepository
                .findBySupersededByIsNullAndExpiryDateIsNotNullAndExpiryDateLessThanEqual(any()))
                .thenReturn(List.of(
                        document(5L, van, DocumentType.INSURANCE, today.minusDays(10)),
                        document(6L, van, DocumentType.ROUTE_PERMIT, today.plusDays(14))));

        Page<FleetAlertResponse> critical =
                alertService.getAlerts(0, 10, new AlertFilter(AlertSeverity.CRITICAL, null));

        assertEquals(1, critical.getTotalElements());
        assertEquals(AlertType.DOCUMENT_EXPIRED, critical.getContent().get(0).type());
    }

    @Test
    void theTypeFilterNarrowsToOneKindOfProblem() {
        Vehicle van = vehicle(1L, "DHA-METRO-GA-12-3456");
        when(documentRepository
                .findBySupersededByIsNullAndExpiryDateIsNotNullAndExpiryDateLessThanEqual(any()))
                .thenReturn(List.of(document(5L, van, DocumentType.INSURANCE, today.minusDays(10))));
        when(maintenanceService.dueBy(any()))
                .thenReturn(List.of(record(11L, van, today.minusDays(1))));

        Page<FleetAlertResponse> services = alertService.getAlerts(0, 10,
                new AlertFilter(null, AlertType.MAINTENANCE_OVERDUE));

        assertEquals(1, services.getTotalElements());
        assertEquals(11L, services.getContent().get(0).referenceId());
    }

    /** Paging is applied to the sorted feed, not to each source. */
    @Test
    void pagingWalksTheOrderedFeed() {
        Vehicle van = vehicle(1L, "DHA-METRO-GA-12-3456");
        when(documentRepository
                .findBySupersededByIsNullAndExpiryDateIsNotNullAndExpiryDateLessThanEqual(any()))
                .thenReturn(List.of(
                        document(5L, van, DocumentType.INSURANCE, today.minusDays(10)),
                        document(6L, van, DocumentType.TAX_TOKEN, today.minusDays(5)),
                        document(7L, van, DocumentType.ROUTE_PERMIT, today.plusDays(5))));

        Page<FleetAlertResponse> first = alertService.getAlerts(0, 2, new AlertFilter(null, null));
        Page<FleetAlertResponse> second = alertService.getAlerts(1, 2, new AlertFilter(null, null));

        assertEquals(3, first.getTotalElements());
        assertTrue(first.hasNext());
        assertEquals(List.of(5L, 6L),
                first.getContent().stream().map(FleetAlertResponse::referenceId).toList());
        assertEquals(List.of(7L),
                second.getContent().stream().map(FleetAlertResponse::referenceId).toList());
        assertTrue(!second.hasNext());
    }

    @Test
    void aPageBeyondTheEndIsEmptyRatherThanAnError() {
        Page<FleetAlertResponse> page = alertService.getAlerts(5, 10, new AlertFilter(null, null));

        assertTrue(page.getContent().isEmpty());
    }

    @Test
    void thePagingLimitsAreTheSameAsEveryOtherList() {
        assertEquals("Page size must not be greater than 100",
                assertThrows(IllegalArgumentException.class,
                        () -> alertService.getAlerts(0, 101, null)).getMessage());
        assertThrows(IllegalArgumentException.class,
                () -> alertService.getAlerts(-1, 10, null));
        assertThrows(IllegalArgumentException.class,
                () -> alertService.getAlerts(0, 0, null));
    }
}
