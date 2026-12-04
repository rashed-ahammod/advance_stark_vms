package com.example.stark_group_vms.controller;

import com.example.stark_group_vms.dto.DriverAssignmentResponse;
import com.example.stark_group_vms.dto.DriverResponse;
import com.example.stark_group_vms.dto.FleetAlertResponse;
import com.example.stark_group_vms.dto.MaintenanceRecordResponse;
import com.example.stark_group_vms.dto.VehicleDocumentResponse;
import com.example.stark_group_vms.dto.VehicleOverviewResponse;
import com.example.stark_group_vms.dto.VehicleOverviewResponse.AssignmentOverview;
import com.example.stark_group_vms.dto.VehicleOverviewResponse.DocumentOverview;
import com.example.stark_group_vms.dto.VehicleOverviewResponse.MaintenanceOverview;
import com.example.stark_group_vms.dto.VehicleResponse;
import com.example.stark_group_vms.enums.AlertSeverity;
import com.example.stark_group_vms.enums.AlertType;
import com.example.stark_group_vms.enums.DocumentExpiryStatus;
import com.example.stark_group_vms.enums.DocumentType;
import com.example.stark_group_vms.enums.DriverStatus;
import com.example.stark_group_vms.enums.FuelType;
import com.example.stark_group_vms.enums.MaintenanceType;
import com.example.stark_group_vms.enums.VehicleStatus;
import com.example.stark_group_vms.enums.VehicleType;
import com.example.stark_group_vms.exception.GlobalExceptionHandler;
import com.example.stark_group_vms.exception.ResourceNotFoundException;
import com.example.stark_group_vms.service.VehicleOverviewService;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.setup.MockMvcBuilders;

import java.math.BigDecimal;
import java.time.LocalDate;
import java.time.LocalDateTime;
import java.util.List;

import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.when;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.delete;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

class VehicleOverviewControllerTest {

    private MockMvc mockMvc;
    private VehicleOverviewService overviewService;

    @BeforeEach
    void setUp() {
        overviewService = mock(VehicleOverviewService.class);
        mockMvc = MockMvcBuilders
                .standaloneSetup(new VehicleOverviewController(overviewService))
                .setControllerAdvice(new GlobalExceptionHandler())
                .build();
    }

    private VehicleOverviewResponse sample() {
        LocalDate today = LocalDate.of(2026, 12, 5);
        VehicleResponse vehicle = new VehicleResponse(1L, "DHA-METRO-GA-12-3456",
                VehicleType.CAR, "Toyota", "Corolla", 2023, "Silver", FuelType.HYBRID, 5,
                84500, true, LocalDateTime.of(2026, 12, 1, 10, 0), 7L, "Rahim Uddin",
                "+8801711000000", VehicleStatus.IN_USE,
                LocalDateTime.of(2026, 11, 1, 9, 0), LocalDateTime.of(2026, 12, 1, 9, 0));
        DriverResponse driver = new DriverResponse(7L, "Rahim Uddin", "+8801711000000",
                "DK-2019-0098765", LocalDate.of(2026, 12, 20), DocumentExpiryStatus.EXPIRING_SOON,
                15L, "1990123456789", LocalDate.of(1990, 5, 17), "rahim@example.com",
                "Dhanmondi, Dhaka", LocalDate.of(2021, 3, 1), false, null, DriverStatus.ACTIVE,
                LocalDateTime.of(2026, 11, 1, 9, 0), LocalDateTime.of(2026, 11, 1, 9, 0));
        VehicleDocumentResponse nextToExpire = new VehicleDocumentResponse(5L, 1L,
                "DHA-METRO-GA-12-3456", DocumentType.INSURANCE, "INS-2026-0001",
                LocalDate.of(2025, 11, 1), LocalDate.of(2026, 11, 1),
                DocumentExpiryStatus.EXPIRED, -34L, "insurance.pdf", "application/pdf",
                24_576L, null, false, null,
                LocalDateTime.of(2025, 11, 1, 9, 0), LocalDateTime.of(2025, 11, 1, 9, 0));
        MaintenanceRecordResponse lastService = new MaintenanceRecordResponse(12L, 1L,
                "DHA-METRO-GA-12-3456", LocalDate.of(2026, 11, 30), MaintenanceType.OIL_CHANGE,
                new BigDecimal("3000.00"), "Rahim Motors", "+8801811000000", 84500,
                LocalDate.of(2026, 12, 30), null,
                LocalDateTime.of(2026, 11, 30, 9, 0), LocalDateTime.of(2026, 11, 30, 9, 0));
        DriverAssignmentResponse current = new DriverAssignmentResponse(9L, 1L,
                "DHA-METRO-GA-12-3456", 7L, "Rahim Uddin",
                LocalDateTime.of(2026, 12, 1, 9, 0), null, true, 4L);
        FleetAlertResponse alert = new FleetAlertResponse(AlertType.DOCUMENT_EXPIRED,
                AlertSeverity.CRITICAL, 1L, "DHA-METRO-GA-12-3456", 7L, "Rahim Uddin",
                5L, "INSURANCE", LocalDate.of(2026, 11, 1), -34L);

        return new VehicleOverviewResponse(today, vehicle, driver,
                new DocumentOverview(4, 1, 1, 1, 1, 2, 30, nextToExpire),
                new MaintenanceOverview(6, new BigDecimal("18500.50"), lastService,
                        LocalDate.of(2026, 12, 30), 25L),
                new AssignmentOverview(3, current),
                List.of(alert));
    }

    @Test
    void getOverview_returnsEverySectionInOneBody() throws Exception {
        when(overviewService.getOverview(1L)).thenReturn(sample());

        mockMvc.perform(get("/api/vehicles/1/overview"))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.asOf").value("2026-12-05"))
                .andExpect(jsonPath("$.vehicle.vehicleNumber").value("DHA-METRO-GA-12-3456"))
                .andExpect(jsonPath("$.vehicle.hasPhoto").value(true))
                .andExpect(jsonPath("$.driver.fullName").value("Rahim Uddin"))
                .andExpect(jsonPath("$.driver.licenceExpiryStatus").value("EXPIRING_SOON"))
                .andExpect(jsonPath("$.documents.total").value(4))
                .andExpect(jsonPath("$.documents.expired").value(1))
                .andExpect(jsonPath("$.documents.archived").value(2))
                .andExpect(jsonPath("$.documents.warningDays").value(30))
                .andExpect(jsonPath("$.documents.nextToExpire.id").value(5))
                .andExpect(jsonPath("$.documents.nextToExpire.expiryStatus").value("EXPIRED"))
                .andExpect(jsonPath("$.maintenance.totalRecords").value(6))
                .andExpect(jsonPath("$.maintenance.totalCost").value(18500.50))
                .andExpect(jsonPath("$.maintenance.lastService.id").value(12))
                .andExpect(jsonPath("$.maintenance.nextServiceDate").value("2026-12-30"))
                .andExpect(jsonPath("$.maintenance.daysUntilNextService").value(25))
                .andExpect(jsonPath("$.assignments.total").value(3))
                .andExpect(jsonPath("$.assignments.current.active").value(true))
                .andExpect(jsonPath("$.alerts[0].type").value("DOCUMENT_EXPIRED"))
                .andExpect(jsonPath("$.alerts[0].daysRemaining").value(-34));
    }

    /**
     * The nested objects are the very records the dedicated endpoints return, so a
     * client renders them with the code it already has.
     */
    @Test
    void getOverview_nestsTheSameShapesTheEndpointsReturn() throws Exception {
        when(overviewService.getOverview(1L)).thenReturn(sample());

        mockMvc.perform(get("/api/vehicles/1/overview"))
                .andExpect(jsonPath("$.documents.nextToExpire.vehicleNumber")
                        .value("DHA-METRO-GA-12-3456"))
                .andExpect(jsonPath("$.documents.nextToExpire.fileName").value("insurance.pdf"))
                .andExpect(jsonPath("$.maintenance.lastService.workshopName")
                        .value("Rahim Motors"))
                .andExpect(jsonPath("$.assignments.current.driverName").value("Rahim Uddin"))
                .andExpect(jsonPath("$.alerts[0].referenceType").value("INSURANCE"));
    }

    @Test
    void getOverview_unknownVehicleIs404() throws Exception {
        when(overviewService.getOverview(9L))
                .thenThrow(new ResourceNotFoundException("Vehicle not found with id: 9"));

        mockMvc.perform(get("/api/vehicles/9/overview"))
                .andExpect(status().isNotFound())
                .andExpect(jsonPath("$.status").value(404))
                .andExpect(jsonPath("$.message").value("Vehicle not found with id: 9"));
    }

    /** Nothing is written through an overview. */
    @Test
    void theOverviewIsReadOnly() throws Exception {
        mockMvc.perform(post("/api/vehicles/1/overview"))
                .andExpect(status().isMethodNotAllowed());
        mockMvc.perform(delete("/api/vehicles/1/overview"))
                .andExpect(status().isMethodNotAllowed());
    }
}
