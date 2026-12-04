package com.example.stark_group_vms.service;

import com.example.stark_group_vms.config.DocumentProperties;
import com.example.stark_group_vms.dto.DashboardSummaryResponse;
import com.example.stark_group_vms.entity.MaintenanceRecord;
import com.example.stark_group_vms.enums.DriverStatus;
import com.example.stark_group_vms.enums.VehicleStatus;
import com.example.stark_group_vms.repository.DriverRepository;
import com.example.stark_group_vms.repository.MaintenanceRecordRepository;
import com.example.stark_group_vms.repository.VehicleDocumentRepository;
import com.example.stark_group_vms.repository.VehicleRepository;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.mockito.ArgumentCaptor;

import java.math.BigDecimal;
import java.time.LocalDate;
import java.util.List;
import java.util.Optional;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertNull;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;

/**
 * The dashboard's arithmetic: which counts add up to which figure, and over what
 * window. None of it is visible from the controller, which sees a finished object.
 */
class DashboardServiceTest {

    private VehicleRepository vehicleRepository;
    private DriverRepository driverRepository;
    private VehicleDocumentRepository documentRepository;
    private MaintenanceRecordRepository maintenanceRepository;
    private MaintenanceService maintenanceService;
    private DashboardService dashboardService;

    @BeforeEach
    void setUp() {
        vehicleRepository = mock(VehicleRepository.class);
        driverRepository = mock(DriverRepository.class);
        documentRepository = mock(VehicleDocumentRepository.class);
        maintenanceRepository = mock(MaintenanceRecordRepository.class);

        DocumentProperties documentProperties = new DocumentProperties();
        documentProperties.setExpiryWarningDays(30);

        maintenanceService = mock(MaintenanceService.class);
        when(maintenanceService.dueBy(any())).thenReturn(List.of());
        dashboardService = new DashboardService(vehicleRepository, driverRepository,
                documentRepository, maintenanceRepository, maintenanceService,
                documentProperties);

        when(maintenanceRepository.sumCost()).thenReturn(BigDecimal.ZERO);
        when(maintenanceRepository.sumCostSince(any())).thenReturn(BigDecimal.ZERO);
        when(maintenanceRepository.findTopByOrderByServiceDateDesc())
                .thenReturn(Optional.empty());
    }

    @Test
    void activeVehiclesAreAvailablePlusInUse() {
        when(vehicleRepository.count()).thenReturn(12L);
        when(vehicleRepository.countByStatus(VehicleStatus.AVAILABLE)).thenReturn(5L);
        when(vehicleRepository.countByStatus(VehicleStatus.IN_USE)).thenReturn(4L);
        when(vehicleRepository.countByStatus(VehicleStatus.MAINTENANCE)).thenReturn(2L);
        when(vehicleRepository.countByStatus(VehicleStatus.INACTIVE)).thenReturn(1L);

        DashboardSummaryResponse.VehicleSummary vehicles =
                dashboardService.getSummary().vehicles();

        assertEquals(12L, vehicles.total());
        assertEquals(9L, vehicles.active());
        assertEquals(2L, vehicles.underMaintenance());
        assertEquals(1L, vehicles.inactive());
    }

    @Test
    void unassignedDriversAreTotalMinusTheDriversVehiclesPointAt() {
        when(driverRepository.count()).thenReturn(8L);
        when(vehicleRepository.countByDriverIsNotNull()).thenReturn(7L);
        when(driverRepository.countByStatus(DriverStatus.ACTIVE)).thenReturn(6L);

        DashboardSummaryResponse.DriverSummary drivers = dashboardService.getSummary().drivers();

        assertEquals(8L, drivers.total());
        assertEquals(7L, drivers.assigned());
        assertEquals(1L, drivers.unassigned());
        assertEquals(6L, drivers.active());
    }

    @Test
    void licenceCountsUseTheSameWindowDocumentsDo() {
        LocalDate today = LocalDate.now();
        when(driverRepository.count()).thenReturn(8L);
        when(driverRepository.countByLicenceExpiryDateBefore(today)).thenReturn(2L);
        when(driverRepository.countByLicenceExpiryDateBetween(today, today.plusDays(30)))
                .thenReturn(1L);
        when(driverRepository.countByLicenceExpiryDateAfter(today.plusDays(30))).thenReturn(4L);
        when(driverRepository.countByLicenceExpiryDateIsNull()).thenReturn(1L);

        DashboardSummaryResponse.LicenceSummary licences =
                dashboardService.getSummary().drivers().licences();

        assertEquals(2L, licences.expired());
        assertEquals(1L, licences.expiringSoon());
        assertEquals(4L, licences.valid());
        assertEquals(1L, licences.noExpiry());
        assertEquals(30, licences.warningDays());
        assertEquals(8L, licences.expired() + licences.expiringSoon()
                + licences.valid() + licences.noExpiry());
    }

    /** The counts must use the same boundaries DocumentExpiryStatus derives from. */
    @Test
    void documentCountsUseTheWarningWindowInclusively() {
        LocalDate today = LocalDate.now();
        when(documentRepository.countBySupersededByIsNull()).thenReturn(20L);
        when(documentRepository.countBySupersededByIsNullAndExpiryDateBefore(today))
                .thenReturn(3L);
        when(documentRepository
                .countBySupersededByIsNullAndExpiryDateBetween(today, today.plusDays(30)))
                .thenReturn(4L);
        when(documentRepository
                .countBySupersededByIsNullAndExpiryDateAfter(today.plusDays(30)))
                .thenReturn(11L);
        when(documentRepository.countBySupersededByIsNullAndExpiryDateIsNull()).thenReturn(2L);
        when(documentRepository.countBySupersededByIsNotNull()).thenReturn(6L);

        DashboardSummaryResponse.DocumentSummary documents =
                dashboardService.getSummary().documents();

        assertEquals(20L, documents.total());
        assertEquals(3L, documents.expired());
        assertEquals(4L, documents.expiringSoon());
        assertEquals(11L, documents.valid());
        assertEquals(2L, documents.noExpiry());
        assertEquals(6L, documents.archived());
        assertEquals(30, documents.warningDays());
        assertEquals(20L, documents.expired() + documents.expiringSoon()
                + documents.valid() + documents.noExpiry());
    }

    @Test
    void aShorterWarningWindowIsReportedAndUsed() {
        DocumentProperties sevenDays = new DocumentProperties();
        sevenDays.setExpiryWarningDays(7);
        DashboardService service = new DashboardService(vehicleRepository, driverRepository,
                documentRepository, maintenanceRepository, maintenanceService, sevenDays);
        when(maintenanceRepository.sumCost()).thenReturn(BigDecimal.ZERO);
        when(maintenanceRepository.sumCostSince(any())).thenReturn(BigDecimal.ZERO);

        DashboardSummaryResponse.DocumentSummary documents = service.getSummary().documents();

        assertEquals(7, documents.warningDays());
        ArgumentCaptor<LocalDate> from = ArgumentCaptor.forClass(LocalDate.class);
        ArgumentCaptor<LocalDate> to = ArgumentCaptor.forClass(LocalDate.class);
        verify(documentRepository)
                .countBySupersededByIsNullAndExpiryDateBetween(from.capture(), to.capture());
        assertEquals(LocalDate.now().plusDays(7), to.getValue());
    }

    @Test
    void maintenanceWindowsAreThirtyDaysBackAndThirtyDaysAhead() {
        when(maintenanceRepository.count()).thenReturn(15L);
        when(maintenanceRepository.sumCost()).thenReturn(new BigDecimal("184500.25"));
        when(maintenanceRepository.sumCostSince(any())).thenReturn(new BigDecimal("36200.00"));

        DashboardSummaryResponse.MaintenanceSummary maintenance =
                dashboardService.getSummary().maintenance();

        assertEquals(15L, maintenance.totalRecords());
        assertEquals(new BigDecimal("184500.25"), maintenance.totalCost());
        assertEquals(new BigDecimal("36200.00"), maintenance.costLast30Days());

        LocalDate today = LocalDate.now();
        verify(maintenanceRepository).countByServiceDateGreaterThanEqual(today.minusDays(30));
        verify(maintenanceService).dueBy(today.plusDays(MaintenanceService.DUE_SOON_WINDOW_DAYS));
    }

    /**
     * The figure says "next 30 days", so an overdue service is not one of them -
     * and it comes from the same list the alerts feed reports, which is what keeps
     * the dashboard's number and the feed's length from disagreeing.
     */
    @Test
    void dueSoonCountsOnlyServicesStillAhead() {
        LocalDate today = LocalDate.now();
        when(maintenanceService.dueBy(any())).thenReturn(List.of(
                dueRecord(today.minusDays(5)),
                dueRecord(today),
                dueRecord(today.plusDays(20))));

        assertEquals(2, dashboardService.getSummary().maintenance().dueInNext30Days());
    }

    private MaintenanceRecord dueRecord(LocalDate nextServiceDate) {
        MaintenanceRecord record = new MaintenanceRecord();
        record.setNextServiceDate(nextServiceDate);
        return record;
    }

    @Test
    void anEmptyFleetReportsZeroAndNoLastService() {
        DashboardSummaryResponse summary = dashboardService.getSummary();

        assertEquals(0L, summary.vehicles().total());
        assertEquals(0L, summary.documents().total());
        assertEquals(BigDecimal.ZERO, summary.maintenance().totalCost());
        assertNull(summary.maintenance().lastServiceDate());
    }

    @Test
    void lastServiceDateComesFromTheMostRecentRecord() {
        MaintenanceRecord latest = new MaintenanceRecord();
        latest.setServiceDate(LocalDate.of(2026, 11, 28));
        when(maintenanceRepository.findTopByOrderByServiceDateDesc())
                .thenReturn(Optional.of(latest));

        assertEquals(LocalDate.of(2026, 11, 28),
                dashboardService.getSummary().maintenance().lastServiceDate());
    }
}
