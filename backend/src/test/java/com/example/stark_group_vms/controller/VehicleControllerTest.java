package com.example.stark_group_vms.controller;

import com.example.stark_group_vms.dto.VehicleFilter;
import com.example.stark_group_vms.dto.VehicleResponse;
import com.example.stark_group_vms.dto.VehicleStatusResponse;
import com.example.stark_group_vms.entity.Vehicle;
import com.example.stark_group_vms.enums.FuelType;
import com.example.stark_group_vms.enums.VehicleStatus;
import com.example.stark_group_vms.enums.VehicleType;
import com.example.stark_group_vms.exception.DuplicateResourceException;
import com.example.stark_group_vms.exception.GlobalExceptionHandler;
import com.example.stark_group_vms.exception.ResourceInUseException;
import com.example.stark_group_vms.exception.ResourceNotFoundException;
import com.example.stark_group_vms.service.VehicleService;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.mockito.ArgumentCaptor;
import org.springframework.data.domain.Page;
import org.springframework.data.domain.PageImpl;
import org.springframework.data.domain.PageRequest;
import org.springframework.http.MediaType;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.setup.MockMvcBuilders;

import java.time.LocalDateTime;
import java.util.List;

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

class VehicleControllerTest {

    private MockMvc mockMvc;
    private VehicleService vehicleService;

    @BeforeEach
    void setUp() {
        vehicleService = mock(VehicleService.class);
        VehicleController controller = new VehicleController(vehicleService);
        mockMvc = MockMvcBuilders.standaloneSetup(controller)
                .setControllerAdvice(new GlobalExceptionHandler())
                .build();
    }

    private VehicleResponse sampleVehicleResponse() {
        return new VehicleResponse(
                1L,
                "DHA-METRO-GA-12-3456",
                VehicleType.CAR,
                "Toyota",
                "Corolla",
                2023,
                "Silver",
                FuelType.HYBRID,
                5,
                84500,
                false,
                null,
                null,
                "Rahim Uddin",
                "+8801711000000",
                VehicleStatus.AVAILABLE,
                LocalDateTime.now(),
                LocalDateTime.now()
        );
    }

    @Test
    void getVehicles_returnsPagedResponseJson() throws Exception {
        VehicleResponse v = sampleVehicleResponse();
        Page<VehicleResponse> page = new PageImpl<>(List.of(v), PageRequest.of(0, 10), 1);
        when(vehicleService.getVehicles(eq(0), eq(10), any(), any(), any(VehicleFilter.class)))
                .thenReturn(page);

        mockMvc.perform(get("/api/vehicles")
                        .param("page", "0")
                        .param("size", "10"))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.content[0].id").value(1))
                .andExpect(jsonPath("$.content[0].vehicleNumber").value("DHA-METRO-GA-12-3456"))
                .andExpect(jsonPath("$.hasNext").value(false))
                .andExpect(jsonPath("$.totalElements").value(1));
    }

    @Test
    void getVehicles_passesSearchFilterAndSortToTheService() throws Exception {
        Page<VehicleResponse> page = new PageImpl<>(List.of(sampleVehicleResponse()),
                PageRequest.of(0, 10), 1);
        ArgumentCaptor<VehicleFilter> filter = ArgumentCaptor.forClass(VehicleFilter.class);
        when(vehicleService.getVehicles(eq(0), eq(10), eq("vehicleNumber"), eq("asc"),
                filter.capture())).thenReturn(page);

        mockMvc.perform(get("/api/vehicles")
                        .param("search", "DHA")
                        .param("status", "AVAILABLE")
                        .param("vehicleType", "CAR")
                        .param("fuelType", "HYBRID")
                        .param("sortBy", "vehicleNumber")
                        .param("sortDir", "asc"))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.totalElements").value(1));

        VehicleFilter captured = filter.getValue();
        org.junit.jupiter.api.Assertions.assertEquals("DHA", captured.search());
        org.junit.jupiter.api.Assertions.assertEquals(VehicleStatus.AVAILABLE, captured.status());
        org.junit.jupiter.api.Assertions.assertEquals(VehicleType.CAR, captured.vehicleType());
        org.junit.jupiter.api.Assertions.assertEquals(FuelType.HYBRID, captured.fuelType());
    }

    @Test
    void getVehicles_passesTheDriverFiltersToTheService() throws Exception {
        Page<VehicleResponse> page = new PageImpl<>(List.of(sampleVehicleResponse()),
                PageRequest.of(0, 10), 1);
        ArgumentCaptor<VehicleFilter> filter = ArgumentCaptor.forClass(VehicleFilter.class);
        when(vehicleService.getVehicles(eq(0), eq(10), isNull(), isNull(), filter.capture()))
                .thenReturn(page);

        mockMvc.perform(get("/api/vehicles")
                        .param("driverId", "5")
                        .param("assigned", "true"))
                .andExpect(status().isOk());

        VehicleFilter captured = filter.getValue();
        org.junit.jupiter.api.Assertions.assertEquals(5L, captured.driverId());
        org.junit.jupiter.api.Assertions.assertEquals(Boolean.TRUE, captured.assigned());
    }

    /** Absent must stay null: false would narrow to vehicles with no driver. */
    @Test
    void getVehicles_withoutTheAssignedParameter_leavesItNull() throws Exception {
        Page<VehicleResponse> page = new PageImpl<>(List.of(), PageRequest.of(0, 10), 0);
        ArgumentCaptor<VehicleFilter> filter = ArgumentCaptor.forClass(VehicleFilter.class);
        when(vehicleService.getVehicles(eq(0), eq(10), isNull(), isNull(), filter.capture()))
                .thenReturn(page);

        mockMvc.perform(get("/api/vehicles")).andExpect(status().isOk());

        org.junit.jupiter.api.Assertions.assertNull(filter.getValue().assigned());
        org.junit.jupiter.api.Assertions.assertNull(filter.getValue().driverId());
    }

    @Test
    void getVehicles_withoutParameters_passesAnEmptyFilter() throws Exception {
        Page<VehicleResponse> page = new PageImpl<>(List.of(), PageRequest.of(0, 10), 0);
        ArgumentCaptor<VehicleFilter> filter = ArgumentCaptor.forClass(VehicleFilter.class);
        when(vehicleService.getVehicles(eq(0), eq(10), isNull(), isNull(), filter.capture()))
                .thenReturn(page);

        mockMvc.perform(get("/api/vehicles"))
                .andExpect(status().isOk());

        VehicleFilter captured = filter.getValue();
        org.junit.jupiter.api.Assertions.assertNull(captured.search());
        org.junit.jupiter.api.Assertions.assertNull(captured.status());
    }

    @Test
    void getVehicles_unknownSortField_returns400() throws Exception {
        when(vehicleService.getVehicles(eq(0), eq(10), eq("password"), any(),
                any(VehicleFilter.class)))
                .thenThrow(new IllegalArgumentException(
                        "Cannot sort by 'password'. Allowed values: brand, id, model"));

        mockMvc.perform(get("/api/vehicles").param("sortBy", "password"))
                .andExpect(status().isBadRequest())
                .andExpect(jsonPath("$.message").value(
                        org.hamcrest.Matchers.containsString("Cannot sort by 'password'")));
    }

    @Test
    void getVehicles_unknownFilterEnum_returns400WithAllowedValues() throws Exception {
        mockMvc.perform(get("/api/vehicles").param("status", "SOLD"))
                .andExpect(status().isBadRequest())
                .andExpect(jsonPath("$.errors.status").isNotEmpty())
                .andExpect(jsonPath("$.message").value(
                        org.hamcrest.Matchers.containsString(
                                "Allowed values: AVAILABLE, IN_USE, MAINTENANCE, INACTIVE")));
    }

    @Test
    void getVehicleById_returnsVehicle() throws Exception {
        when(vehicleService.getVehicleById(1L)).thenReturn(sampleVehicleResponse());

        mockMvc.perform(get("/api/vehicles/1"))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.id").value(1))
                .andExpect(jsonPath("$.vehicleNumber").value("DHA-METRO-GA-12-3456"));
    }

    @Test
    void getVehicleById_notFound_returns404() throws Exception {
        when(vehicleService.getVehicleById(99L))
                .thenThrow(new ResourceNotFoundException("Vehicle not found with id: 99"));

        mockMvc.perform(get("/api/vehicles/99"))
                .andExpect(status().isNotFound())
                .andExpect(jsonPath("$.message").value("Vehicle not found with id: 99"));
    }

    @Test
    void createVehicle_valid_returns201() throws Exception {
        when(vehicleService.createVehicle(any(Vehicle.class))).thenReturn(sampleVehicleResponse());

        String payload = """
                {
                  "vehicleNumber": "DHA-METRO-GA-12-3456",
                  "vehicleType": "CAR",
                  "brand": "Toyota",
                  "model": "Corolla",
                  "manufacturingYear": 2023,
                  "color": "Silver",
                  "fuelType": "HYBRID",
                  "seatingCapacity": 5,
                  "driverName": "Rahim Uddin",
                  "driverPhone": "+8801711000000",
                  "status": "AVAILABLE"
                }
                """;

        mockMvc.perform(post("/api/vehicles")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(payload))
                .andExpect(status().isCreated())
                .andExpect(jsonPath("$.id").value(1))
                .andExpect(jsonPath("$.vehicleNumber").value("DHA-METRO-GA-12-3456"));
    }

    @Test
    void createVehicle_onlyRequiredFields_returns201() throws Exception {
        when(vehicleService.createVehicle(any(Vehicle.class))).thenReturn(sampleVehicleResponse());

        String payload = """
                {
                  "vehicleNumber": "DHA-METRO-GA-12-3456",
                  "vehicleType": "CAR",
                  "brand": "Toyota",
                  "model": "Corolla"
                }
                """;

        mockMvc.perform(post("/api/vehicles")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(payload))
                .andExpect(status().isCreated())
                .andExpect(jsonPath("$.id").value(1));
    }

    @Test
    void createVehicle_duplicateNumber_returns409() throws Exception {
        when(vehicleService.createVehicle(any(Vehicle.class)))
                .thenThrow(new DuplicateResourceException("Vehicle with number 'DHA-METRO-GA-12-3456' already exists"));

        String payload = """
                {
                  "vehicleNumber": "DHA-METRO-GA-12-3456",
                  "vehicleType": "CAR",
                  "brand": "Toyota",
                  "model": "Corolla",
                  "fuelType": "HYBRID"
                }
                """;

        mockMvc.perform(post("/api/vehicles")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(payload))
                .andExpect(status().isConflict())
                .andExpect(jsonPath("$.status").value(409))
                .andExpect(jsonPath("$.message").value("Vehicle with number 'DHA-METRO-GA-12-3456' already exists"));
    }

    @Test
    void createVehicle_validationError_returns400() throws Exception {
        String invalidPayload = """
                {
                  "vehicleNumber": "",
                  "brand": "",
                  "model": ""
                }
                """;

        mockMvc.perform(post("/api/vehicles")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(invalidPayload))
                .andExpect(status().isBadRequest())
                .andExpect(jsonPath("$.status").value(400))
                .andExpect(jsonPath("$.message").isNotEmpty())
                .andExpect(jsonPath("$.errors.vehicleNumber").value("Vehicle number is required"))
                .andExpect(jsonPath("$.errors.vehicleType").value("Vehicle type is required"));
    }

    @Test
    void createVehicle_invalidEnum_returns400WithFieldError() throws Exception {
        String payload = """
                {
                  "vehicleNumber": "DHA-METRO-GA-12-3456",
                  "vehicleType": "Car",
                  "brand": "Toyota",
                  "model": "Corolla"
                }
                """;

        mockMvc.perform(post("/api/vehicles")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(payload))
                .andExpect(status().isBadRequest())
                .andExpect(jsonPath("$.status").value(400))
                .andExpect(jsonPath("$.errors.vehicleType").isNotEmpty())
                .andExpect(jsonPath("$.message").value(
                        org.hamcrest.Matchers.containsString("Allowed values: CAR, SUV")));
    }

    @Test
    void updateVehicle_valid_returns200() throws Exception {
        VehicleResponse updated = new VehicleResponse(
                1L,
                "DHA-METRO-GA-12-3456",
                VehicleType.CAR,
                "Toyota",
                "Corolla",
                2023,
                "Black",
                FuelType.HYBRID,
                5,
                84500,
                false,
                null,
                null,
                "Rahim Uddin",
                "+8801711000000",
                VehicleStatus.AVAILABLE,
                LocalDateTime.now(),
                LocalDateTime.now()
        );
        when(vehicleService.updateVehicle(eq(1L), any(Vehicle.class))).thenReturn(updated);

        String payload = """
                {
                  "vehicleNumber": "DHA-METRO-GA-12-3456",
                  "vehicleType": "CAR",
                  "brand": "Toyota",
                  "model": "Corolla",
                  "fuelType": "HYBRID",
                  "color": "Black"
                }
                """;

        mockMvc.perform(put("/api/vehicles/1")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(payload))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.color").value("Black"));
    }

    @Test
    void getVehicleStatus_returnsCurrentStateAndAllowedTransitions() throws Exception {
        when(vehicleService.getStatus(1L)).thenReturn(new VehicleStatusResponse(
                1L,
                "DHA-METRO-GA-12-3456",
                VehicleStatus.AVAILABLE,
                List.of(VehicleStatus.IN_USE, VehicleStatus.MAINTENANCE, VehicleStatus.INACTIVE),
                true
        ));

        mockMvc.perform(get("/api/vehicles/1/status"))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.status").value("AVAILABLE"))
                .andExpect(jsonPath("$.driverAssigned").value(true))
                .andExpect(jsonPath("$.allowedTransitions[0]").value("IN_USE"))
                .andExpect(jsonPath("$.allowedTransitions.length()").value(3));
    }

    @Test
    void changeVehicleStatus_valid_returns200() throws Exception {
        VehicleResponse inUse = new VehicleResponse(
                1L,
                "DHA-METRO-GA-12-3456",
                VehicleType.CAR,
                "Toyota",
                "Corolla",
                2023,
                "Silver",
                FuelType.HYBRID,
                5,
                84500,
                false,
                null,
                7L,
                "Rahim Uddin",
                "+8801711000000",
                VehicleStatus.IN_USE,
                LocalDateTime.now(),
                LocalDateTime.now()
        );
        when(vehicleService.changeStatus(1L, VehicleStatus.IN_USE)).thenReturn(inUse);

        mockMvc.perform(put("/api/vehicles/1/status/IN_USE"))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.status").value("IN_USE"));
    }

    @Test
    void changeVehicleStatus_forbiddenTransition_returns400() throws Exception {
        when(vehicleService.changeStatus(1L, VehicleStatus.INACTIVE))
                .thenThrow(new IllegalArgumentException(
                        "Vehicle status cannot change from IN_USE to INACTIVE. "
                                + "Allowed from IN_USE: AVAILABLE, MAINTENANCE"));

        mockMvc.perform(put("/api/vehicles/1/status/INACTIVE"))
                .andExpect(status().isBadRequest())
                .andExpect(jsonPath("$.status").value(400))
                .andExpect(jsonPath("$.message").value(
                        "Vehicle status cannot change from IN_USE to INACTIVE. "
                                + "Allowed from IN_USE: AVAILABLE, MAINTENANCE"));
    }

    @Test
    void changeVehicleStatus_inUseWithoutDriver_returns400() throws Exception {
        when(vehicleService.changeStatus(1L, VehicleStatus.IN_USE))
                .thenThrow(new IllegalArgumentException(
                        "A vehicle cannot be set to IN_USE without an assigned driver"));

        mockMvc.perform(put("/api/vehicles/1/status/IN_USE"))
                .andExpect(status().isBadRequest())
                .andExpect(jsonPath("$.message").value(
                        "A vehicle cannot be set to IN_USE without an assigned driver"));
    }

    @Test
    void changeVehicleStatus_unknownStatus_returns400WithAllowedValues() throws Exception {
        mockMvc.perform(put("/api/vehicles/1/status/SOLD"))
                .andExpect(status().isBadRequest())
                .andExpect(jsonPath("$.status").value(400))
                .andExpect(jsonPath("$.errors.status").isNotEmpty())
                .andExpect(jsonPath("$.message").value(
                        org.hamcrest.Matchers.containsString(
                                "Allowed values: AVAILABLE, IN_USE, MAINTENANCE, INACTIVE")));
    }

    private VehicleResponse assignedVehicleResponse() {
        return new VehicleResponse(
                1L,
                "DHA-METRO-GA-12-3456",
                VehicleType.CAR,
                "Toyota",
                "Corolla",
                2023,
                "Silver",
                FuelType.HYBRID,
                5,
                84500,
                false,
                null,
                7L,
                "Rahim Uddin",
                "+8801711000000",
                VehicleStatus.AVAILABLE,
                LocalDateTime.now(),
                LocalDateTime.now()
        );
    }

    @Test
    void assignDriver_valid_returns200WithDriverId() throws Exception {
        when(vehicleService.assignDriver(1L, 7L)).thenReturn(assignedVehicleResponse());

        mockMvc.perform(put("/api/vehicles/1/driver/7"))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.driverId").value(7))
                .andExpect(jsonPath("$.driverName").value("Rahim Uddin"))
                .andExpect(jsonPath("$.driverPhone").value("+8801711000000"));
    }

    @Test
    void assignDriver_unknownDriver_returns404() throws Exception {
        when(vehicleService.assignDriver(1L, 99L))
                .thenThrow(new ResourceNotFoundException("Driver not found with id: 99"));

        mockMvc.perform(put("/api/vehicles/1/driver/99"))
                .andExpect(status().isNotFound())
                .andExpect(jsonPath("$.message").value("Driver not found with id: 99"));
    }

    @Test
    void assignDriver_driverAlreadyAssigned_returns409() throws Exception {
        when(vehicleService.assignDriver(2L, 7L))
                .thenThrow(new ResourceInUseException(
                        "Driver 'Rahim Uddin' is already assigned to vehicle 'DHA-METRO-GA-12-3456'"));

        mockMvc.perform(put("/api/vehicles/2/driver/7"))
                .andExpect(status().isConflict())
                .andExpect(jsonPath("$.status").value(409))
                .andExpect(jsonPath("$.message").value(
                        "Driver 'Rahim Uddin' is already assigned to vehicle 'DHA-METRO-GA-12-3456'"));
    }

    @Test
    void assignDriver_inactiveDriver_returns400() throws Exception {
        when(vehicleService.assignDriver(1L, 8L))
                .thenThrow(new IllegalArgumentException(
                        "Driver 'Karim Mia' is SUSPENDED and cannot be assigned to a vehicle"));

        mockMvc.perform(put("/api/vehicles/1/driver/8"))
                .andExpect(status().isBadRequest())
                .andExpect(jsonPath("$.status").value(400))
                .andExpect(jsonPath("$.message").value(
                        "Driver 'Karim Mia' is SUSPENDED and cannot be assigned to a vehicle"));
    }

    @Test
    void unassignDriver_returns200WithClearedDriverFields() throws Exception {
        when(vehicleService.unassignDriver(1L)).thenReturn(new VehicleResponse(
                1L,
                "DHA-METRO-GA-12-3456",
                VehicleType.CAR,
                "Toyota",
                "Corolla",
                2023,
                "Silver",
                FuelType.HYBRID,
                5,
                84500,
                false,
                null,
                null,
                null,
                null,
                VehicleStatus.AVAILABLE,
                LocalDateTime.now(),
                LocalDateTime.now()
        ));

        mockMvc.perform(delete("/api/vehicles/1/driver"))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.driverId").doesNotExist())
                .andExpect(jsonPath("$.driverName").doesNotExist())
                .andExpect(jsonPath("$.driverPhone").doesNotExist());
    }

    @Test
    void deleteVehicle_returns204() throws Exception {
        doNothing().when(vehicleService).deleteVehicle(1L);

        mockMvc.perform(delete("/api/vehicles/1"))
                .andExpect(status().isNoContent());
    }
}
