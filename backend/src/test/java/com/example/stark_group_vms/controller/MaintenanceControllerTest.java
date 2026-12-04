package com.example.stark_group_vms.controller;

import com.example.stark_group_vms.dto.MaintenanceFilter;
import com.example.stark_group_vms.dto.MaintenanceRecordResponse;
import com.example.stark_group_vms.enums.MaintenanceType;
import com.example.stark_group_vms.exception.GlobalExceptionHandler;
import com.example.stark_group_vms.service.MaintenanceService;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.mockito.ArgumentCaptor;
import org.springframework.data.domain.Page;
import org.springframework.data.domain.PageImpl;
import org.springframework.data.domain.PageRequest;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.setup.MockMvcBuilders;

import java.math.BigDecimal;
import java.time.LocalDate;
import java.time.LocalDateTime;
import java.util.List;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertNull;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.ArgumentMatchers.isNull;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.when;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

class MaintenanceControllerTest {

    private MockMvc mockMvc;
    private MaintenanceService maintenanceService;

    @BeforeEach
    void setUp() {
        maintenanceService = mock(MaintenanceService.class);
        MaintenanceController controller = new MaintenanceController(maintenanceService);
        mockMvc = MockMvcBuilders.standaloneSetup(controller)
                .setControllerAdvice(new GlobalExceptionHandler())
                .build();
    }

    private MaintenanceRecordResponse sampleRecord() {
        return new MaintenanceRecordResponse(
                3L,
                1L,
                "DHA-METRO-GA-12-3456",
                LocalDate.of(2026, 11, 20),
                MaintenanceType.BRAKE_SERVICE,
                new BigDecimal("8200.50"),
                "Rangs Workshop",
                "+8801711222333",
                84_500,
                null,
                null,
                LocalDateTime.now(),
                LocalDateTime.now()
        );
    }

    @Test
    void getRecords_returnsFleetWideList() throws Exception {
        Page<MaintenanceRecordResponse> page =
                new PageImpl<>(List.of(sampleRecord()), PageRequest.of(0, 10), 1);
        when(maintenanceService.getRecords(eq(0), eq(10), any(), any(),
                any(MaintenanceFilter.class))).thenReturn(page);

        mockMvc.perform(get("/api/maintenance"))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.content[0].vehicleNumber").value("DHA-METRO-GA-12-3456"))
                .andExpect(jsonPath("$.content[0].maintenanceType").value("BRAKE_SERVICE"))
                .andExpect(jsonPath("$.content[0].cost").value(8200.50))
                .andExpect(jsonPath("$.totalElements").value(1));
    }

    @Test
    void getRecords_passesEveryFilterToTheService() throws Exception {
        Page<MaintenanceRecordResponse> page = new PageImpl<>(List.of(), PageRequest.of(0, 10), 0);
        ArgumentCaptor<MaintenanceFilter> filter =
                ArgumentCaptor.forClass(MaintenanceFilter.class);
        when(maintenanceService.getRecords(eq(0), eq(10), eq("cost"), eq("desc"),
                filter.capture())).thenReturn(page);

        mockMvc.perform(get("/api/maintenance")
                        .param("search", "Navana")
                        .param("maintenanceType", "OIL_CHANGE")
                        .param("vehicleId", "7")
                        .param("from", "2026-01-01")
                        .param("to", "2026-12-31")
                        .param("sortBy", "cost")
                        .param("sortDir", "desc"))
                .andExpect(status().isOk());

        MaintenanceFilter captured = filter.getValue();
        assertEquals("Navana", captured.search());
        assertEquals(MaintenanceType.OIL_CHANGE, captured.maintenanceType());
        assertEquals(7L, captured.vehicleId());
        assertEquals(LocalDate.of(2026, 1, 1), captured.from());
        assertEquals(LocalDate.of(2026, 12, 31), captured.to());
    }

    @Test
    void getRecords_withoutParameters_passesAnEmptyFilter() throws Exception {
        Page<MaintenanceRecordResponse> page = new PageImpl<>(List.of(), PageRequest.of(0, 10), 0);
        ArgumentCaptor<MaintenanceFilter> filter =
                ArgumentCaptor.forClass(MaintenanceFilter.class);
        when(maintenanceService.getRecords(eq(0), eq(10), isNull(), isNull(), filter.capture()))
                .thenReturn(page);

        mockMvc.perform(get("/api/maintenance"))
                .andExpect(status().isOk());

        assertNull(filter.getValue().search());
        assertNull(filter.getValue().from());
        assertNull(filter.getValue().to());
    }

    @Test
    void getRecords_reversedDateRange_returns400() throws Exception {
        when(maintenanceService.getRecords(eq(0), eq(10), any(), any(),
                any(MaintenanceFilter.class)))
                .thenThrow(new IllegalArgumentException("'to' must not be before 'from'"));

        mockMvc.perform(get("/api/maintenance")
                        .param("from", "2026-12-31")
                        .param("to", "2026-01-01"))
                .andExpect(status().isBadRequest())
                .andExpect(jsonPath("$.message").value("'to' must not be before 'from'"));
    }

    @Test
    void getRecords_malformedDate_returns400() throws Exception {
        mockMvc.perform(get("/api/maintenance").param("from", "01-01-2026"))
                .andExpect(status().isBadRequest())
                .andExpect(jsonPath("$.status").value(400));
    }

    @Test
    void getRecords_unknownMaintenanceType_returns400WithAllowedValues() throws Exception {
        mockMvc.perform(get("/api/maintenance").param("maintenanceType", "PAINT_JOB"))
                .andExpect(status().isBadRequest())
                .andExpect(jsonPath("$.errors.maintenanceType").isNotEmpty())
                .andExpect(jsonPath("$.message").value(
                        org.hamcrest.Matchers.containsString("Allowed values: ROUTINE_SERVICE")));
    }
}
