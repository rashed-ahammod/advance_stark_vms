package com.example.stark_group_vms.controller;

import com.example.stark_group_vms.dto.DashboardSummaryResponse;
import com.example.stark_group_vms.dto.DashboardSummaryResponse.DocumentSummary;
import com.example.stark_group_vms.dto.DashboardSummaryResponse.DriverSummary;
import com.example.stark_group_vms.dto.DashboardSummaryResponse.LicenceSummary;
import com.example.stark_group_vms.dto.DashboardSummaryResponse.MaintenanceSummary;
import com.example.stark_group_vms.dto.DashboardSummaryResponse.VehicleSummary;
import com.example.stark_group_vms.exception.GlobalExceptionHandler;
import com.example.stark_group_vms.service.DashboardService;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.setup.MockMvcBuilders;

import java.math.BigDecimal;
import java.time.LocalDate;

import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.when;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

class DashboardControllerTest {

    private MockMvc mockMvc;
    private DashboardService dashboardService;

    @BeforeEach
    void setUp() {
        dashboardService = mock(DashboardService.class);
        DashboardController controller = new DashboardController(dashboardService);
        mockMvc = MockMvcBuilders.standaloneSetup(controller)
                .setControllerAdvice(new GlobalExceptionHandler())
                .build();
    }

    @Test
    void getSummary_returnsEverySection() throws Exception {
        when(dashboardService.getSummary()).thenReturn(new DashboardSummaryResponse(
                LocalDate.of(2026, 12, 4),
                new VehicleSummary(12, 9, 5, 4, 2, 1, 7, 5),
                new DriverSummary(8, 6, 1, 1, 0, 7, 1, new LicenceSummary(2, 1, 4, 1, 30)),
                new DocumentSummary(20, 3, 4, 11, 2, 6, 30),
                new MaintenanceSummary(15, new BigDecimal("184500.25"), 4,
                        new BigDecimal("36200.00"), LocalDate.of(2026, 11, 28), 3)));

        mockMvc.perform(get("/api/dashboard/summary"))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.asOf").value("2026-12-04"))
                .andExpect(jsonPath("$.vehicles.total").value(12))
                .andExpect(jsonPath("$.vehicles.active").value(9))
                .andExpect(jsonPath("$.vehicles.underMaintenance").value(2))
                .andExpect(jsonPath("$.vehicles.withoutDriver").value(5))
                .andExpect(jsonPath("$.drivers.total").value(8))
                .andExpect(jsonPath("$.drivers.unassigned").value(1))
                .andExpect(jsonPath("$.drivers.licences.expired").value(2))
                .andExpect(jsonPath("$.drivers.licences.expiringSoon").value(1))
                .andExpect(jsonPath("$.drivers.licences.warningDays").value(30))
                .andExpect(jsonPath("$.documents.expired").value(3))
                .andExpect(jsonPath("$.documents.expiringSoon").value(4))
                .andExpect(jsonPath("$.documents.archived").value(6))
                .andExpect(jsonPath("$.documents.warningDays").value(30))
                .andExpect(jsonPath("$.maintenance.totalRecords").value(15))
                .andExpect(jsonPath("$.maintenance.totalCost").value(184500.25))
                .andExpect(jsonPath("$.maintenance.lastServiceDate").value("2026-11-28"))
                .andExpect(jsonPath("$.maintenance.dueInNext30Days").value(3));
    }

    @Test
    void getSummary_emptyFleet_returnsZerosNotNulls() throws Exception {
        when(dashboardService.getSummary()).thenReturn(new DashboardSummaryResponse(
                LocalDate.of(2026, 12, 4),
                new VehicleSummary(0, 0, 0, 0, 0, 0, 0, 0),
                new DriverSummary(0, 0, 0, 0, 0, 0, 0, new LicenceSummary(0, 0, 0, 0, 30)),
                new DocumentSummary(0, 0, 0, 0, 0, 0, 30),
                new MaintenanceSummary(0, BigDecimal.ZERO, 0, BigDecimal.ZERO, null, 0)));

        mockMvc.perform(get("/api/dashboard/summary"))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.vehicles.total").value(0))
                .andExpect(jsonPath("$.maintenance.totalCost").value(0))
                .andExpect(jsonPath("$.maintenance.lastServiceDate").doesNotExist());
    }
}
