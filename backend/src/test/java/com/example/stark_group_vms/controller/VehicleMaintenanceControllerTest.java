package com.example.stark_group_vms.controller;

import com.example.stark_group_vms.dto.MaintenanceRecordResponse;
import com.example.stark_group_vms.entity.MaintenanceRecord;
import com.example.stark_group_vms.enums.MaintenanceType;
import com.example.stark_group_vms.exception.GlobalExceptionHandler;
import com.example.stark_group_vms.exception.ResourceNotFoundException;
import com.example.stark_group_vms.service.MaintenanceService;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.data.domain.Page;
import org.springframework.data.domain.PageImpl;
import org.springframework.data.domain.PageRequest;
import org.springframework.http.MediaType;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.setup.MockMvcBuilders;

import java.math.BigDecimal;
import java.time.LocalDate;
import java.time.LocalDateTime;
import java.util.List;

import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.Mockito.doNothing;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.when;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.delete;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.put;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

class VehicleMaintenanceControllerTest {

    private MockMvc mockMvc;
    private MaintenanceService maintenanceService;

    @BeforeEach
    void setUp() {
        maintenanceService = mock(MaintenanceService.class);
        VehicleMaintenanceController controller =
                new VehicleMaintenanceController(maintenanceService);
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
                MaintenanceType.OIL_CHANGE,
                new BigDecimal("4500.00"),
                "Navana Workshop, Tejgaon",
                "+8801711222333",
                84_500,
                LocalDate.of(2027, 5, 20),
                "Engine oil and filter replaced",
                LocalDateTime.now(),
                LocalDateTime.now()
        );
    }

    @Test
    void getHistory_returnsPagedResponseJson() throws Exception {
        Page<MaintenanceRecordResponse> page =
                new PageImpl<>(List.of(sampleRecord()), PageRequest.of(0, 10), 1);
        when(maintenanceService.getHistory(eq(1L), eq(0), eq(10), any(), any()))
                .thenReturn(page);

        mockMvc.perform(get("/api/vehicles/1/maintenance"))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.content[0].id").value(3))
                .andExpect(jsonPath("$.content[0].vehicleNumber").value("DHA-METRO-GA-12-3456"))
                .andExpect(jsonPath("$.content[0].maintenanceType").value("OIL_CHANGE"))
                .andExpect(jsonPath("$.content[0].cost").value(4500.00))
                .andExpect(jsonPath("$.content[0].workshopName")
                        .value("Navana Workshop, Tejgaon"))
                .andExpect(jsonPath("$.totalElements").value(1));
    }

    @Test
    void getHistory_unknownVehicle_returns404() throws Exception {
        when(maintenanceService.getHistory(eq(99L), eq(0), eq(10), any(), any()))
                .thenThrow(new ResourceNotFoundException("Vehicle not found with id: 99"));

        mockMvc.perform(get("/api/vehicles/99/maintenance"))
                .andExpect(status().isNotFound())
                .andExpect(jsonPath("$.message").value("Vehicle not found with id: 99"));
    }

    @Test
    void getRecord_notFound_returns404() throws Exception {
        when(maintenanceService.getRecord(1L, 99L)).thenThrow(
                new ResourceNotFoundException("Maintenance record not found with id: 99"));

        mockMvc.perform(get("/api/vehicles/1/maintenance/99"))
                .andExpect(status().isNotFound())
                .andExpect(jsonPath("$.message")
                        .value("Maintenance record not found with id: 99"));
    }

    @Test
    void createRecord_valid_returns201() throws Exception {
        when(maintenanceService.createRecord(eq(1L), any(MaintenanceRecord.class)))
                .thenReturn(sampleRecord());

        String payload = """
                {
                  "serviceDate": "2026-11-20",
                  "maintenanceType": "OIL_CHANGE",
                  "cost": 4500.00,
                  "workshopName": "Navana Workshop, Tejgaon",
                  "workshopContact": "+8801711222333",
                  "odometerReading": 84500,
                  "nextServiceDate": "2027-05-20",
                  "notes": "Engine oil and filter replaced"
                }
                """;

        mockMvc.perform(post("/api/vehicles/1/maintenance")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(payload))
                .andExpect(status().isCreated())
                .andExpect(jsonPath("$.id").value(3))
                .andExpect(jsonPath("$.odometerReading").value(84500));
    }

    @Test
    void createRecord_onlyRequiredFields_returns201() throws Exception {
        when(maintenanceService.createRecord(eq(1L), any(MaintenanceRecord.class)))
                .thenReturn(sampleRecord());

        String payload = """
                {
                  "serviceDate": "2026-11-20",
                  "maintenanceType": "OIL_CHANGE"
                }
                """;

        mockMvc.perform(post("/api/vehicles/1/maintenance")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(payload))
                .andExpect(status().isCreated());
    }

    @Test
    void createRecord_missingRequiredFields_returns400() throws Exception {
        mockMvc.perform(post("/api/vehicles/1/maintenance")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{}"))
                .andExpect(status().isBadRequest())
                .andExpect(jsonPath("$.errors.serviceDate").value("Service date is required"))
                .andExpect(jsonPath("$.errors.maintenanceType")
                        .value("Maintenance type is required"));
    }

    @Test
    void createRecord_negativeCost_returns400() throws Exception {
        String payload = """
                {
                  "serviceDate": "2026-11-20",
                  "maintenanceType": "OIL_CHANGE",
                  "cost": -1
                }
                """;

        mockMvc.perform(post("/api/vehicles/1/maintenance")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(payload))
                .andExpect(status().isBadRequest())
                .andExpect(jsonPath("$.errors.cost").value("Cost must not be negative"));
    }

    @Test
    void createRecord_unknownMaintenanceType_returns400WithAllowedValues() throws Exception {
        String payload = """
                {
                  "serviceDate": "2026-11-20",
                  "maintenanceType": "PAINT_JOB"
                }
                """;

        mockMvc.perform(post("/api/vehicles/1/maintenance")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(payload))
                .andExpect(status().isBadRequest())
                .andExpect(jsonPath("$.message").value(
                        org.hamcrest.Matchers.containsString("Allowed values: ROUTINE_SERVICE")));
    }

    @Test
    void createRecord_nextServiceBeforeServiceDate_returns400() throws Exception {
        when(maintenanceService.createRecord(eq(1L), any(MaintenanceRecord.class)))
                .thenThrow(new IllegalArgumentException(
                        "Next service date must not be before the service date"));

        String payload = """
                {
                  "serviceDate": "2026-11-20",
                  "maintenanceType": "OIL_CHANGE",
                  "nextServiceDate": "2026-01-01"
                }
                """;

        mockMvc.perform(post("/api/vehicles/1/maintenance")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(payload))
                .andExpect(status().isBadRequest())
                .andExpect(jsonPath("$.message")
                        .value("Next service date must not be before the service date"));
    }

    @Test
    void updateRecord_valid_returns200() throws Exception {
        when(maintenanceService.updateRecord(eq(1L), eq(3L), any(MaintenanceRecord.class)))
                .thenReturn(sampleRecord());

        String payload = """
                {
                  "serviceDate": "2026-11-20",
                  "maintenanceType": "OIL_CHANGE",
                  "cost": 4500.00
                }
                """;

        mockMvc.perform(put("/api/vehicles/1/maintenance/3")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(payload))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.cost").value(4500.00));
    }

    @Test
    void deleteRecord_returns204() throws Exception {
        doNothing().when(maintenanceService).deleteRecord(1L, 3L);

        mockMvc.perform(delete("/api/vehicles/1/maintenance/3"))
                .andExpect(status().isNoContent());
    }
}
