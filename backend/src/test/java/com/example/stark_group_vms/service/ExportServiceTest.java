package com.example.stark_group_vms.service;

import com.example.stark_group_vms.config.ExportProperties;
import com.example.stark_group_vms.dto.AssignmentFilter;
import com.example.stark_group_vms.dto.CsvExport;
import com.example.stark_group_vms.dto.DocumentFilter;
import com.example.stark_group_vms.dto.DriverAssignmentResponse;
import com.example.stark_group_vms.dto.DriverFilter;
import com.example.stark_group_vms.dto.DriverResponse;
import com.example.stark_group_vms.dto.MaintenanceFilter;
import com.example.stark_group_vms.dto.MaintenanceRecordResponse;
import com.example.stark_group_vms.dto.VehicleFilter;
import com.example.stark_group_vms.dto.VehicleResponse;
import com.example.stark_group_vms.enums.DocumentExpiryStatus;
import com.example.stark_group_vms.enums.DriverStatus;
import com.example.stark_group_vms.enums.FuelType;
import com.example.stark_group_vms.enums.MaintenanceType;
import com.example.stark_group_vms.enums.VehicleStatus;
import com.example.stark_group_vms.enums.VehicleType;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.data.domain.Page;
import org.springframework.data.domain.PageImpl;
import org.springframework.data.domain.PageRequest;

import java.math.BigDecimal;
import java.nio.charset.StandardCharsets;
import java.time.LocalDate;
import java.time.LocalDateTime;
import java.util.List;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertThrows;
import static org.junit.jupiter.api.Assertions.assertTrue;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.anyInt;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;

/**
 * The parts of an export that can be wrong without anyone noticing: the escaping,
 * the empty cells, and whether every page of a long list made it into the file.
 */
class ExportServiceTest {

    private VehicleService vehicleService;
    private DriverService driverService;
    private VehicleDocumentService documentService;
    private MaintenanceService maintenanceService;
    private AssignmentService assignmentService;
    private ExportProperties exportProperties;
    private ExportService exportService;

    @BeforeEach
    void setUp() {
        vehicleService = mock(VehicleService.class);
        driverService = mock(DriverService.class);
        documentService = mock(VehicleDocumentService.class);
        maintenanceService = mock(MaintenanceService.class);
        assignmentService = mock(AssignmentService.class);
        exportProperties = new ExportProperties();
        exportService = new ExportService(vehicleService, driverService, documentService,
                maintenanceService, assignmentService, exportProperties);
    }

    private VehicleResponse vehicle(long id, String number, String brand) {
        return new VehicleResponse(id, number, VehicleType.CAR, brand, "Corolla", 2023,
                "Silver", FuelType.HYBRID, 5, 84500, false, null, null, null, null,
                VehicleStatus.AVAILABLE, LocalDateTime.of(2026, 11, 1, 9, 0),
                LocalDateTime.of(2026, 11, 1, 9, 0));
    }

    private String csv(CsvExport export) {
        return new String(export.content(), StandardCharsets.UTF_8);
    }

    private List<String> rows(CsvExport export) {
        // The mark is not part of any row; strip it before splitting.
        String text = csv(export).substring(1);
        return List.of(text.split("\r\n"));
    }

    @Test
    void theFileStartsWithAByteOrderMarkSoExcelReadsItAsUtf8() {
        when(vehicleService.getVehicles(anyInt(), anyInt(), any(), any(), any()))
                .thenReturn(new PageImpl<>(List.of(), PageRequest.of(0, 500), 0));

        byte[] content = exportService.exportVehicles(null, null, filter()).content();

        assertEquals((byte) 0xEF, content[0]);
        assertEquals((byte) 0xBB, content[1]);
        assertEquals((byte) 0xBF, content[2]);
    }

    private VehicleFilter filter() {
        return new VehicleFilter(null, null, null, null, null, null);
    }

    /** An empty list is still a file: the header alone, so a client sees the columns. */
    @Test
    void anEmptyListExportsItsHeaderAndNothingElse() {
        when(vehicleService.getVehicles(anyInt(), anyInt(), any(), any(), any()))
                .thenReturn(new PageImpl<>(List.of(), PageRequest.of(0, 500), 0));

        CsvExport export = exportService.exportVehicles(null, null, filter());

        assertEquals(1, rows(export).size());
        assertTrue(rows(export).get(0).startsWith("id,vehicleNumber,vehicleType"),
                rows(export).get(0));
    }

    @Test
    void theFileNameCarriesTheListAndTheDate() {
        when(vehicleService.getVehicles(anyInt(), anyInt(), any(), any(), any()))
                .thenReturn(new PageImpl<>(List.of(), PageRequest.of(0, 500), 0));

        assertEquals("vehicles-" + LocalDate.now() + ".csv",
                exportService.exportVehicles(null, null, filter()).fileName());
    }

    /**
     * An export reads through the list services, which refuse a page above 100. A
     * read size configured above that must be clamped, or every export would fail
     * with the lists' page-size error.
     */
    @Test
    void theReadSizeNeverExceedsWhatTheListsAccept() {
        exportProperties.setPageSize(5000);
        when(vehicleService.getVehicles(anyInt(), anyInt(), any(), any(), any()))
                .thenReturn(new PageImpl<>(List.of(), PageRequest.of(0, 100), 0));

        exportService.exportVehicles(null, null, filter());

        verify(vehicleService).getVehicles(0, VehicleService.MAX_PAGE_SIZE, null, null,
                filter());
    }

    /**
     * The one thing a hand-rolled CSV always gets wrong. A comma in an address
     * shifts every later column of that row, and the file still opens.
     */
    @Test
    void aFieldWithACommaQuoteOrNewlineIsEscaped() {
        DriverResponse awkward = new DriverResponse(1L, "Rahim, Uddin", "+8801711000000",
                "DK-1", null, DocumentExpiryStatus.NO_EXPIRY, null, null, null, null,
                "House 12, Road 5\nDhanmondi \"West\", Dhaka", null, false, null,
                DriverStatus.ACTIVE, LocalDateTime.of(2026, 11, 1, 9, 0),
                LocalDateTime.of(2026, 11, 1, 9, 0));
        when(driverService.getDrivers(anyInt(), anyInt(), any(), any(), any()))
                .thenReturn(new PageImpl<>(List.of(awkward), PageRequest.of(0, 500), 1));

        String text = csv(exportService.exportDrivers(null, null,
                new DriverFilter(null, null, null, null)));

        assertTrue(text.contains("\"Rahim, Uddin\""), text);
        // The quotes inside are doubled, and the newline stays inside the quoted field.
        assertTrue(text.contains("\"House 12, Road 5\nDhanmondi \"\"West\"\", Dhaka\""), text);
    }

    /** Rows end CRLF, as RFC 4180 says and as Excel expects. */
    @Test
    void rowsAreSeparatedByCarriageReturnLineFeed() {
        when(vehicleService.getVehicles(anyInt(), anyInt(), any(), any(), any()))
                .thenReturn(new PageImpl<>(List.of(vehicle(1L, "DHA-1", "Toyota")),
                        PageRequest.of(0, 500), 1));

        String text = csv(exportService.exportVehicles(null, null, filter()));

        assertTrue(text.contains("\r\n"), text);
        assertFalse(text.replace("\r\n", "").contains("\n"), text);
    }

    /** A null is an empty cell, not the word "null". */
    @Test
    void anAbsentValueIsAnEmptyCell() {
        when(vehicleService.getVehicles(anyInt(), anyInt(), any(), any(), any()))
                .thenReturn(new PageImpl<>(List.of(vehicle(1L, "DHA-1", "Toyota")),
                        PageRequest.of(0, 500), 1));

        String row = rows(exportService.exportVehicles(null, null, filter())).get(1);

        assertFalse(row.contains("null"), row);
        // driverId, driverName, driverPhone and status are all unset on this vehicle.
        assertTrue(row.contains(",,,"), row);
    }

    /** A cost must not arrive as 1.2E+4 in a spreadsheet. */
    @Test
    void aCostIsWrittenPlainRatherThanInScientificNotation() {
        MaintenanceRecordResponse record = new MaintenanceRecordResponse(1L, 1L, "DHA-1",
                LocalDate.of(2026, 11, 1), MaintenanceType.ROUTINE_SERVICE,
                new BigDecimal("12000.00"), null, null, null, null, null,
                LocalDateTime.of(2026, 11, 1, 9, 0), LocalDateTime.of(2026, 11, 1, 9, 0));
        when(maintenanceService.getRecords(anyInt(), anyInt(), any(), any(), any()))
                .thenReturn(new PageImpl<>(List.of(record), PageRequest.of(0, 500), 1));

        String row = rows(exportService.exportMaintenance(null, null,
                new MaintenanceFilter(null, null, null, null, null))).get(1);

        assertTrue(row.contains("12000.00"), row);
    }

    /**
     * The export is the whole filtered list, so it reads every page. A file holding
     * only the first page would look complete and be wrong.
     */
    @Test
    void everyPageOfALongListReachesTheFile() {
        exportProperties.setPageSize(2);
        when(vehicleService.getVehicles(eq(0), eq(2), any(), any(), any()))
                .thenReturn(new PageImpl<>(List.of(vehicle(1L, "DHA-1", "Toyota"),
                        vehicle(2L, "DHA-2", "Honda")), PageRequest.of(0, 2), 5));
        when(vehicleService.getVehicles(eq(1), eq(2), any(), any(), any()))
                .thenReturn(new PageImpl<>(List.of(vehicle(3L, "DHA-3", "Nissan"),
                        vehicle(4L, "DHA-4", "Mazda")), PageRequest.of(1, 2), 5));
        when(vehicleService.getVehicles(eq(2), eq(2), any(), any(), any()))
                .thenReturn(new PageImpl<>(List.of(vehicle(5L, "DHA-5", "Kia")),
                        PageRequest.of(2, 2), 5));

        List<String> rows = rows(exportService.exportVehicles(null, null, filter()));

        assertEquals(6, rows.size());
        assertTrue(rows.get(1).startsWith("1,DHA-1"), rows.get(1));
        assertTrue(rows.get(5).startsWith("5,DHA-5"), rows.get(5));
    }

    /**
     * Refused before a byte is written, rather than cut short. A CSV missing rows
     * but looking complete gets forwarded and acted on.
     */
    @Test
    void anExportOverTheLimitIsRefusedRatherThanTruncated() {
        exportProperties.setMaxRows(2);
        // A one-row page of a 50-row list. PageImpl recomputes the total when the
        // content is shorter than the page, so the page size here has to be 1 for
        // the fixture to report the 50 it is meant to.
        when(vehicleService.getVehicles(anyInt(), anyInt(), any(), any(), any()))
                .thenReturn(new PageImpl<>(List.of(vehicle(1L, "DHA-1", "Toyota")),
                        PageRequest.of(0, 1), 50));

        String message = assertThrows(IllegalArgumentException.class,
                () -> exportService.exportVehicles(null, null, filter())).getMessage();

        assertTrue(message.contains("50 rows"), message);
        assertTrue(message.contains("limit of 2"), message);
        assertTrue(message.contains("Narrow it"), message);
    }

    /**
     * The rows come from the list service with the caller's own filter and sort, so
     * the file cannot disagree with the screen it was taken from.
     */
    @Test
    void theFilterAndSortAreHandedToTheListItself() {
        VehicleFilter onlyAvailable = new VehicleFilter(
                "toyota", VehicleStatus.AVAILABLE, null, null, null, true);
        when(vehicleService.getVehicles(anyInt(), anyInt(), any(), any(), any()))
                .thenReturn(new PageImpl<>(List.of(), PageRequest.of(0, 500), 0));

        exportService.exportVehicles("brand", "asc", onlyAvailable);

        verify(vehicleService).getVehicles(0, exportProperties.getPageSize(), "brand", "asc",
                onlyAvailable);
    }

    @Test
    void anUnknownSortFieldIsRejectedByTheListsOwnRule() {
        when(vehicleService.getVehicles(anyInt(), anyInt(), eq("password"), any(), any()))
                .thenThrow(new IllegalArgumentException("Cannot sort by 'password'"));

        assertThrows(IllegalArgumentException.class,
                () -> exportService.exportVehicles("password", "asc", filter()));
    }

    @Test
    void everyListHasAnExportAndNamesItsOwnFile() {
        when(documentService.getAllDocuments(anyInt(), anyInt(), any(), any(), any()))
                .thenReturn(new PageImpl<>(List.of(), PageRequest.of(0, 500), 0));
        when(assignmentService.getAssignments(anyInt(), anyInt(), any(), any(), any()))
                .thenReturn(new PageImpl<>(List.of(), PageRequest.of(0, 500), 0));
        when(maintenanceService.getRecords(anyInt(), anyInt(), any(), any(), any()))
                .thenReturn(new PageImpl<>(List.of(), PageRequest.of(0, 500), 0));
        when(driverService.getDrivers(anyInt(), anyInt(), any(), any(), any()))
                .thenReturn(new PageImpl<>(List.of(), PageRequest.of(0, 500), 0));

        assertTrue(exportService.exportDocuments(null, null,
                new DocumentFilter(null, null, null, null, false)).fileName()
                .startsWith("documents-"));
        assertTrue(exportService.exportMaintenance(null, null,
                new MaintenanceFilter(null, null, null, null, null)).fileName()
                .startsWith("maintenance-"));
        assertTrue(exportService.exportAssignments(null, null,
                new AssignmentFilter(null, null, null, null, null, null)).fileName()
                .startsWith("assignments-"));
        assertTrue(exportService.exportDrivers(null, null,
                new DriverFilter(null, null, null, null)).fileName().startsWith("drivers-"));
    }

    /** A spell whose driver was deleted still exports, with the name and no id. */
    @Test
    void anAssignmentWithNoDriverRowStillExportsTheRecordedName() {
        DriverAssignmentResponse spell = new DriverAssignmentResponse(9L, 1L, "DHA-1", null,
                "Karim Mia", LocalDateTime.of(2026, 9, 1, 9, 0),
                LocalDateTime.of(2026, 11, 1, 9, 0), false, 61L);
        when(assignmentService.getAssignments(anyInt(), anyInt(), any(), any(), any()))
                .thenReturn(new PageImpl<>(List.of(spell), PageRequest.of(0, 500), 1));

        String row = rows(exportService.exportAssignments(null, null,
                new AssignmentFilter(null, null, null, null, null, null))).get(1);

        assertEquals("9,1,DHA-1,,Karim Mia,2026-09-01T09:00,2026-11-01T09:00,false,61", row);
    }

    /** Every column in the header has a cell in the row, and no more. */
    @Test
    void theHeaderAndTheRowsHaveTheSameNumberOfColumns() {
        when(vehicleService.getVehicles(anyInt(), anyInt(), any(), any(), any()))
                .thenReturn(new PageImpl<>(List.of(vehicle(1L, "DHA-1", "Toyota")),
                        PageRequest.of(0, 500), 1));

        List<String> rows = rows(exportService.exportVehicles(null, null, filter()));

        assertEquals(rows.get(0).split(",", -1).length, rows.get(1).split(",", -1).length);
    }
}
