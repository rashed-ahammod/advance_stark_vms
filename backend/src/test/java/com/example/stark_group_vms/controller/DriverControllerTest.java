package com.example.stark_group_vms.controller;

import com.example.stark_group_vms.dto.DriverFilter;
import com.example.stark_group_vms.dto.DriverResponse;
import com.example.stark_group_vms.dto.VehicleResponse;
import com.example.stark_group_vms.entity.Driver;
import com.example.stark_group_vms.enums.DocumentExpiryStatus;
import com.example.stark_group_vms.enums.DriverStatus;
import com.example.stark_group_vms.enums.FuelType;
import com.example.stark_group_vms.enums.VehicleStatus;
import com.example.stark_group_vms.enums.VehicleType;
import com.example.stark_group_vms.exception.DuplicateResourceException;
import com.example.stark_group_vms.exception.GlobalExceptionHandler;
import com.example.stark_group_vms.exception.ResourceInUseException;
import com.example.stark_group_vms.exception.ResourceNotFoundException;
import com.example.stark_group_vms.service.DriverService;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.mockito.ArgumentCaptor;
import org.springframework.data.domain.Page;
import org.springframework.data.domain.PageImpl;
import org.springframework.data.domain.PageRequest;
import org.springframework.http.MediaType;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.setup.MockMvcBuilders;

import java.time.LocalDate;
import java.time.LocalDateTime;
import java.util.List;
import java.util.Optional;

import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.ArgumentMatchers.isNull;
import static org.mockito.Mockito.doNothing;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.when;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.delete;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.put;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

class DriverControllerTest {

    private MockMvc mockMvc;
    private DriverService driverService;

    @BeforeEach
    void setUp() {
        driverService = mock(DriverService.class);
        DriverController controller = new DriverController(driverService);
        mockMvc = MockMvcBuilders.standaloneSetup(controller)
                .setControllerAdvice(new GlobalExceptionHandler())
                .build();
    }

    private DriverResponse sampleDriverResponse() {
        return new DriverResponse(
                1L,
                "Rahim Uddin",
                "+8801711000000",
                "DK-2019-0098765",
                LocalDate.of(2030, 12, 31),
                DocumentExpiryStatus.VALID,
                1000L,
                "1990123456789",
                LocalDate.of(1990, 5, 17),
                "rahim.uddin@example.com",
                "House 12, Road 5, Dhanmondi, Dhaka",
                LocalDate.of(2021, 3, 1),
                false,
                null,
                DriverStatus.ACTIVE,
                LocalDateTime.now(),
                LocalDateTime.now()
        );
    }

    @Test
    void getDrivers_returnsPagedResponseJson() throws Exception {
        DriverResponse d = sampleDriverResponse();
        Page<DriverResponse> page = new PageImpl<>(List.of(d), PageRequest.of(0, 10), 1);
        when(driverService.getDrivers(eq(0), eq(10), any(), any(), any(DriverFilter.class)))
                .thenReturn(page);

        mockMvc.perform(get("/api/drivers")
                        .param("page", "0")
                        .param("size", "10"))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.content[0].id").value(1))
                .andExpect(jsonPath("$.content[0].fullName").value("Rahim Uddin"))
                .andExpect(jsonPath("$.content[0].licenceNumber").value("DK-2019-0098765"))
                .andExpect(jsonPath("$.hasNext").value(false))
                .andExpect(jsonPath("$.totalElements").value(1));
    }

    @Test
    void getDrivers_passesSearchAndStatusToTheService() throws Exception {
        Page<DriverResponse> page = new PageImpl<>(List.of(sampleDriverResponse()),
                PageRequest.of(0, 10), 1);
        ArgumentCaptor<DriverFilter> filter = ArgumentCaptor.forClass(DriverFilter.class);
        when(driverService.getDrivers(eq(0), eq(10), eq("fullName"), eq("asc"), filter.capture()))
                .thenReturn(page);

        mockMvc.perform(get("/api/drivers")
                        .param("search", "Rahim")
                        .param("status", "ACTIVE")
                        .param("sortBy", "fullName")
                        .param("sortDir", "asc"))
                .andExpect(status().isOk());

        org.junit.jupiter.api.Assertions.assertEquals("Rahim", filter.getValue().search());
        org.junit.jupiter.api.Assertions.assertEquals(DriverStatus.ACTIVE,
                filter.getValue().status());
    }

    @Test
    void getDrivers_pageSizeAboveTheCap_returns400() throws Exception {
        when(driverService.getDrivers(eq(0), eq(500), any(), any(), any(DriverFilter.class)))
                .thenThrow(new IllegalArgumentException("Page size must not be greater than 100"));

        mockMvc.perform(get("/api/drivers").param("size", "500"))
                .andExpect(status().isBadRequest())
                .andExpect(jsonPath("$.message").value("Page size must not be greater than 100"));
    }

    @Test
    void getDriverById_returnsDriver() throws Exception {
        when(driverService.getDriverById(1L)).thenReturn(sampleDriverResponse());

        mockMvc.perform(get("/api/drivers/1"))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.id").value(1))
                .andExpect(jsonPath("$.phone").value("+8801711000000"))
                .andExpect(jsonPath("$.status").value("ACTIVE"));
    }

    @Test
    void getDriverById_notFound_returns404() throws Exception {
        when(driverService.getDriverById(99L))
                .thenThrow(new ResourceNotFoundException("Driver not found with id: 99"));

        mockMvc.perform(get("/api/drivers/99"))
                .andExpect(status().isNotFound())
                .andExpect(jsonPath("$.message").value("Driver not found with id: 99"));
    }

    @Test
    void createDriver_valid_returns201() throws Exception {
        when(driverService.createDriver(any(Driver.class))).thenReturn(sampleDriverResponse());

        String payload = """
                {
                  "fullName": "Rahim Uddin",
                  "phone": "+8801711000000",
                  "licenceNumber": "DK-2019-0098765",
                  "licenceExpiryDate": "2030-12-31",
                  "nationalId": "1990123456789",
                  "dateOfBirth": "1990-05-17",
                  "email": "rahim.uddin@example.com",
                  "address": "House 12, Road 5, Dhanmondi, Dhaka",
                  "joiningDate": "2021-03-01",
                  "status": "ACTIVE"
                }
                """;

        mockMvc.perform(post("/api/drivers")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(payload))
                .andExpect(status().isCreated())
                .andExpect(jsonPath("$.id").value(1))
                .andExpect(jsonPath("$.licenceExpiryDate").value("2030-12-31"));
    }

    @Test
    void createDriver_onlyRequiredFields_returns201() throws Exception {
        when(driverService.createDriver(any(Driver.class))).thenReturn(sampleDriverResponse());

        String payload = """
                {
                  "fullName": "Rahim Uddin",
                  "phone": "+8801711000000",
                  "licenceNumber": "DK-2019-0098765"
                }
                """;

        mockMvc.perform(post("/api/drivers")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(payload))
                .andExpect(status().isCreated())
                .andExpect(jsonPath("$.id").value(1));
    }

    @Test
    void createDriver_duplicatePhone_returns409() throws Exception {
        when(driverService.createDriver(any(Driver.class)))
                .thenThrow(new DuplicateResourceException("Driver with phone '+8801711000000' already exists"));

        String payload = """
                {
                  "fullName": "Rahim Uddin",
                  "phone": "+8801711000000",
                  "licenceNumber": "DK-2019-0098765"
                }
                """;

        mockMvc.perform(post("/api/drivers")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(payload))
                .andExpect(status().isConflict())
                .andExpect(jsonPath("$.status").value(409))
                .andExpect(jsonPath("$.message").value("Driver with phone '+8801711000000' already exists"));
    }

    @Test
    void createDriver_duplicateLicenceNumber_returns409() throws Exception {
        when(driverService.createDriver(any(Driver.class)))
                .thenThrow(new DuplicateResourceException("Driver with licence number 'DK-2019-0098765' already exists"));

        String payload = """
                {
                  "fullName": "Karim Mia",
                  "phone": "+8801711000001",
                  "licenceNumber": "DK-2019-0098765"
                }
                """;

        mockMvc.perform(post("/api/drivers")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(payload))
                .andExpect(status().isConflict())
                .andExpect(jsonPath("$.status").value(409))
                .andExpect(jsonPath("$.message").value("Driver with licence number 'DK-2019-0098765' already exists"));
    }

    @Test
    void createDriver_validationError_returns400() throws Exception {
        String invalidPayload = """
                {
                  "fullName": "",
                  "phone": "",
                  "licenceNumber": ""
                }
                """;

        mockMvc.perform(post("/api/drivers")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(invalidPayload))
                .andExpect(status().isBadRequest())
                .andExpect(jsonPath("$.status").value(400))
                .andExpect(jsonPath("$.message").isNotEmpty())
                .andExpect(jsonPath("$.errors.fullName").value("Driver name is required"))
                .andExpect(jsonPath("$.errors.phone").value("Phone number is required"))
                .andExpect(jsonPath("$.errors.licenceNumber").value("Licence number is required"));
    }

    @Test
    void createDriver_invalidEmail_returns400WithFieldError() throws Exception {
        String payload = """
                {
                  "fullName": "Rahim Uddin",
                  "phone": "+8801711000000",
                  "licenceNumber": "DK-2019-0098765",
                  "email": "not-an-email"
                }
                """;

        mockMvc.perform(post("/api/drivers")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(payload))
                .andExpect(status().isBadRequest())
                .andExpect(jsonPath("$.status").value(400))
                .andExpect(jsonPath("$.errors.email").value("Email must be a valid address"));
    }

    @Test
    void createDriver_invalidEnum_returns400WithFieldError() throws Exception {
        String payload = """
                {
                  "fullName": "Rahim Uddin",
                  "phone": "+8801711000000",
                  "licenceNumber": "DK-2019-0098765",
                  "status": "Active"
                }
                """;

        mockMvc.perform(post("/api/drivers")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(payload))
                .andExpect(status().isBadRequest())
                .andExpect(jsonPath("$.status").value(400))
                .andExpect(jsonPath("$.errors.status").isNotEmpty())
                .andExpect(jsonPath("$.message").value(
                        org.hamcrest.Matchers.containsString("Allowed values: ACTIVE, INACTIVE")));
    }

    @Test
    void updateDriver_valid_returns200() throws Exception {
        DriverResponse updated = new DriverResponse(
                1L,
                "Rahim Uddin",
                "+8801711000000",
                "DK-2019-0098765",
                LocalDate.of(2030, 12, 31),
                DocumentExpiryStatus.VALID,
                1000L,
                "1990123456789",
                LocalDate.of(1990, 5, 17),
                "rahim.uddin@example.com",
                "House 12, Road 5, Dhanmondi, Dhaka",
                LocalDate.of(2021, 3, 1),
                false,
                null,
                DriverStatus.ON_LEAVE,
                LocalDateTime.now(),
                LocalDateTime.now()
        );
        when(driverService.updateDriver(eq(1L), any(Driver.class))).thenReturn(updated);

        String payload = """
                {
                  "fullName": "Rahim Uddin",
                  "phone": "+8801711000000",
                  "licenceNumber": "DK-2019-0098765",
                  "status": "ON_LEAVE"
                }
                """;

        mockMvc.perform(put("/api/drivers/1")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(payload))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.status").value("ON_LEAVE"));
    }

    @Test
    void deleteDriver_returns204() throws Exception {
        doNothing().when(driverService).deleteDriver(1L);

        mockMvc.perform(delete("/api/drivers/1"))
                .andExpect(status().isNoContent());
    }

    @Test
    void deleteDriver_assignedToVehicle_returns409() throws Exception {
        org.mockito.Mockito.doThrow(new ResourceInUseException(
                        "Driver 'Rahim Uddin' is assigned to vehicle 'DHA-METRO-GA-12-3456' and cannot be deleted"))
                .when(driverService).deleteDriver(1L);

        mockMvc.perform(delete("/api/drivers/1"))
                .andExpect(status().isConflict())
                .andExpect(jsonPath("$.status").value(409))
                .andExpect(jsonPath("$.message").value(
                        "Driver 'Rahim Uddin' is assigned to vehicle 'DHA-METRO-GA-12-3456' and cannot be deleted"));
    }

    @Test
    void getDrivers_passesTheLicenceAndAssignedFiltersToTheService() throws Exception {
        Page<DriverResponse> page = new PageImpl<>(List.of(sampleDriverResponse()),
                PageRequest.of(0, 10), 1);
        ArgumentCaptor<DriverFilter> filter = ArgumentCaptor.forClass(DriverFilter.class);
        when(driverService.getDrivers(eq(0), eq(10), isNull(), isNull(), filter.capture()))
                .thenReturn(page);

        mockMvc.perform(get("/api/drivers")
                        .param("licenceExpiryStatus", "EXPIRED")
                        .param("assigned", "false"))
                .andExpect(status().isOk());

        DriverFilter captured = filter.getValue();
        org.junit.jupiter.api.Assertions.assertEquals(
                DocumentExpiryStatus.EXPIRED, captured.licenceExpiryStatus());
        org.junit.jupiter.api.Assertions.assertEquals(Boolean.FALSE, captured.assigned());
    }

    /** Absent means "do not narrow", which must not be confused with false. */
    @Test
    void getDrivers_withoutTheAssignedParameter_leavesItNull() throws Exception {
        Page<DriverResponse> page = new PageImpl<>(List.of(), PageRequest.of(0, 10), 0);
        ArgumentCaptor<DriverFilter> filter = ArgumentCaptor.forClass(DriverFilter.class);
        when(driverService.getDrivers(eq(0), eq(10), isNull(), isNull(), filter.capture()))
                .thenReturn(page);

        mockMvc.perform(get("/api/drivers")).andExpect(status().isOk());

        org.junit.jupiter.api.Assertions.assertNull(filter.getValue().assigned());
        org.junit.jupiter.api.Assertions.assertNull(filter.getValue().licenceExpiryStatus());
    }

    @Test
    void getDrivers_unknownLicenceExpiryStatus_returns400WithTheAllowedValues() throws Exception {
        mockMvc.perform(get("/api/drivers").param("licenceExpiryStatus", "LAPSED"))
                .andExpect(status().isBadRequest())
                .andExpect(jsonPath("$.message", org.hamcrest.Matchers.containsString(
                        "Invalid value 'LAPSED' for licenceExpiryStatus")))
                .andExpect(jsonPath("$.message", org.hamcrest.Matchers.containsString(
                        "EXPIRING_SOON")));
    }

    @Test
    void getDriverById_reportsTheLicenceExpiryStatusAndCountdown() throws Exception {
        when(driverService.getDriverById(1L)).thenReturn(sampleDriverResponse());

        mockMvc.perform(get("/api/drivers/1"))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.licenceExpiryDate").value("2030-12-31"))
                .andExpect(jsonPath("$.licenceExpiryStatus").value("VALID"))
                .andExpect(jsonPath("$.daysUntilLicenceExpiry").value(1000));
    }

    @Test
    void getAssignedVehicle_whenTheDriverHoldsOne_returnsIt() throws Exception {
        when(driverService.getAssignedVehicle(1L)).thenReturn(Optional.of(new VehicleResponse(
                7L, "DHA-METRO-GA-12-3456", VehicleType.CAR, "Toyota", "Corolla", 2023,
                "Silver", FuelType.HYBRID, 5, 84500, false, null, 1L, "Rahim Uddin",
                "+8801711000000",
                VehicleStatus.IN_USE, LocalDateTime.now(), LocalDateTime.now())));

        mockMvc.perform(get("/api/drivers/1/vehicle"))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.id").value(7))
                .andExpect(jsonPath("$.vehicleNumber").value("DHA-METRO-GA-12-3456"))
                .andExpect(jsonPath("$.driverId").value(1));
    }

    /** 204, so a client can tell "nothing assigned" from "no such driver". */
    @Test
    void getAssignedVehicle_whenTheDriverHoldsNone_returns204() throws Exception {
        when(driverService.getAssignedVehicle(1L)).thenReturn(Optional.empty());

        mockMvc.perform(get("/api/drivers/1/vehicle"))
                .andExpect(status().isNoContent());
    }

    @Test
    void getAssignedVehicle_forAMissingDriver_returns404() throws Exception {
        when(driverService.getAssignedVehicle(99L))
                .thenThrow(new ResourceNotFoundException("Driver not found with id: 99"));

        mockMvc.perform(get("/api/drivers/99/vehicle"))
                .andExpect(status().isNotFound())
                .andExpect(jsonPath("$.message").value("Driver not found with id: 99"));
    }
}
