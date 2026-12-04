package com.example.stark_group_vms.controller;

import com.example.stark_group_vms.dto.AlertFilter;
import com.example.stark_group_vms.dto.FleetAlertResponse;
import com.example.stark_group_vms.enums.AlertSeverity;
import com.example.stark_group_vms.enums.AlertType;
import com.example.stark_group_vms.exception.GlobalExceptionHandler;
import com.example.stark_group_vms.service.AlertService;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.mockito.ArgumentCaptor;
import org.springframework.data.domain.Page;
import org.springframework.data.domain.PageImpl;
import org.springframework.data.domain.PageRequest;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.setup.MockMvcBuilders;

import java.time.LocalDate;
import java.util.List;

import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.anyInt;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.delete;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

class AlertControllerTest {

    private MockMvc mockMvc;
    private AlertService alertService;

    @BeforeEach
    void setUp() {
        alertService = mock(AlertService.class);
        mockMvc = MockMvcBuilders.standaloneSetup(new AlertController(alertService))
                .setControllerAdvice(new GlobalExceptionHandler())
                .build();
    }

    private FleetAlertResponse expiredInsurance() {
        return new FleetAlertResponse(
                AlertType.DOCUMENT_EXPIRED,
                AlertSeverity.CRITICAL,
                1L,
                "DHA-METRO-GA-12-3456",
                7L,
                "Rahim Uddin",
                5L,
                "INSURANCE",
                LocalDate.of(2026, 11, 1),
                -34L);
    }

    private FleetAlertResponse expiringLicence() {
        return new FleetAlertResponse(
                AlertType.LICENCE_EXPIRING,
                AlertSeverity.WARNING,
                null,
                null,
                8L,
                "Karim Mia",
                null,
                null,
                LocalDate.of(2026, 12, 20),
                15L);
    }

    @Test
    void getAlerts_returnsThePagedFeed() throws Exception {
        Page<FleetAlertResponse> page = new PageImpl<>(
                List.of(expiredInsurance(), expiringLicence()), PageRequest.of(0, 10), 2);
        when(alertService.getAlerts(eq(0), eq(10), any(AlertFilter.class))).thenReturn(page);

        mockMvc.perform(get("/api/dashboard/alerts"))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.totalElements").value(2))
                .andExpect(jsonPath("$.hasNext").value(false))
                .andExpect(jsonPath("$.content[0].type").value("DOCUMENT_EXPIRED"))
                .andExpect(jsonPath("$.content[0].severity").value("CRITICAL"))
                .andExpect(jsonPath("$.content[0].vehicleNumber").value("DHA-METRO-GA-12-3456"))
                .andExpect(jsonPath("$.content[0].driverName").value("Rahim Uddin"))
                .andExpect(jsonPath("$.content[0].referenceId").value(5))
                .andExpect(jsonPath("$.content[0].referenceType").value("INSURANCE"))
                .andExpect(jsonPath("$.content[0].dueDate").value("2026-11-01"))
                .andExpect(jsonPath("$.content[0].daysRemaining").value(-34))
                .andExpect(jsonPath("$.content[1].vehicleId").doesNotExist())
                .andExpect(jsonPath("$.content[1].referenceId").doesNotExist())
                .andExpect(jsonPath("$.content[1].daysRemaining").value(15));
    }

    @Test
    void getAlerts_passesTheFiltersThrough() throws Exception {
        when(alertService.getAlerts(anyInt(), anyInt(), any(AlertFilter.class)))
                .thenReturn(new PageImpl<>(List.of(), PageRequest.of(0, 10), 0));

        mockMvc.perform(get("/api/dashboard/alerts")
                        .param("page", "1")
                        .param("size", "25")
                        .param("severity", "CRITICAL")
                        .param("type", "MAINTENANCE_OVERDUE"))
                .andExpect(status().isOk());

        ArgumentCaptor<AlertFilter> filter = ArgumentCaptor.forClass(AlertFilter.class);
        verify(alertService).getAlerts(eq(1), eq(25), filter.capture());
        org.junit.jupiter.api.Assertions.assertEquals(
                AlertSeverity.CRITICAL, filter.getValue().severity());
        org.junit.jupiter.api.Assertions.assertEquals(
                AlertType.MAINTENANCE_OVERDUE, filter.getValue().type());
    }

    @Test
    void getAlerts_anUnknownSeverityIs400() throws Exception {
        mockMvc.perform(get("/api/dashboard/alerts").param("severity", "URGENT"))
                .andExpect(status().isBadRequest())
                .andExpect(jsonPath("$.status").value(400));
    }

    @Test
    void getAlerts_anUnknownTypeIs400() throws Exception {
        mockMvc.perform(get("/api/dashboard/alerts").param("type", "TYRE_BURST"))
                .andExpect(status().isBadRequest());
    }

    @Test
    void getAlerts_aPageSizeAboveTheLimitIs400() throws Exception {
        when(alertService.getAlerts(anyInt(), anyInt(), any(AlertFilter.class)))
                .thenThrow(new IllegalArgumentException(
                        "Page size must not be greater than 100"));

        mockMvc.perform(get("/api/dashboard/alerts").param("size", "500"))
                .andExpect(status().isBadRequest())
                .andExpect(jsonPath("$.message").value("Page size must not be greater than 100"));
    }

    /** There is nothing to dismiss: an alert is gone when the problem is. */
    @Test
    void theFeedIsReadOnly() throws Exception {
        mockMvc.perform(post("/api/dashboard/alerts"))
                .andExpect(status().isMethodNotAllowed());
        mockMvc.perform(delete("/api/dashboard/alerts"))
                .andExpect(status().isMethodNotAllowed());
    }
}
