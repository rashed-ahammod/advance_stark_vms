package com.example.stark_group_vms.controller;

import com.example.stark_group_vms.config.DocumentProperties;
import com.example.stark_group_vms.config.ExportProperties;
import com.example.stark_group_vms.config.PhotoProperties;
import com.example.stark_group_vms.config.StorageProperties;
import com.example.stark_group_vms.exception.GlobalExceptionHandler;
import com.example.stark_group_vms.service.MetaService;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.setup.MockMvcBuilders;

import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

/**
 * Built on the real service rather than a mock: what matters about this endpoint
 * is the shape a client actually receives, and the service has no dependencies
 * that would make that awkward.
 */
class MetaControllerTest {

    private MockMvc mockMvc;

    @BeforeEach
    void setUp() {
        MetaService metaService =
                new MetaService(new StorageProperties(), new DocumentProperties(),
                        new PhotoProperties(), new ExportProperties());
        mockMvc = MockMvcBuilders.standaloneSetup(new MetaController(metaService))
                .setControllerAdvice(new GlobalExceptionHandler())
                .build();
    }

    @Test
    void getMeta_returnsTheEnumsAClientBuildsItsDropdownsFrom() throws Exception {
        mockMvc.perform(get("/api/meta"))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.enums.vehicleType[0]").value("CAR"))
                .andExpect(jsonPath("$.enums.fuelType",
                        org.hamcrest.Matchers.hasItem("CNG")))
                .andExpect(jsonPath("$.enums.documentType",
                        org.hamcrest.Matchers.hasItem("TAX_TOKEN")))
                .andExpect(jsonPath("$.enums.maintenanceType",
                        org.hamcrest.Matchers.hasItem("OIL_CHANGE")))
                .andExpect(jsonPath("$.enums.driverStatus",
                        org.hamcrest.Matchers.hasItem("ON_LEAVE")))
                .andExpect(jsonPath("$.enums.expiryStatus",
                        org.hamcrest.Matchers.hasItem("EXPIRING_SOON")));
    }

    @Test
    void getMeta_returnsTheStatusMovesAClientMayOffer() throws Exception {
        mockMvc.perform(get("/api/meta"))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.vehicleStatusTransitions.AVAILABLE",
                        org.hamcrest.Matchers.containsInAnyOrder(
                                "IN_USE", "MAINTENANCE", "INACTIVE")))
                // A vehicle on the road may not be retired straight to INACTIVE.
                .andExpect(jsonPath("$.vehicleStatusTransitions.IN_USE",
                        org.hamcrest.Matchers.containsInAnyOrder("AVAILABLE", "MAINTENANCE")));
    }

    @Test
    void getMeta_returnsEachListsSortingAndTheRequestLimits() throws Exception {
        mockMvc.perform(get("/api/meta"))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.lists.vehicles.sortableFields",
                        org.hamcrest.Matchers.hasItem("vehicleNumber")))
                .andExpect(jsonPath("$.lists.vehicles.defaultSortBy").value("id"))
                .andExpect(jsonPath("$.lists.documents.defaultSortBy").value("expiryDate"))
                .andExpect(jsonPath("$.lists.documents.defaultSortDir").value("asc"))
                .andExpect(jsonPath("$.lists.maintenance.defaultSortBy").value("serviceDate"))
                .andExpect(jsonPath("$.lists.drivers.sortableFields",
                        org.hamcrest.Matchers.hasItem("licenceExpiryDate")))
                .andExpect(jsonPath("$.lists.assignments.sortableFields",
                        org.hamcrest.Matchers.hasItem("assignedAt")))
                .andExpect(jsonPath("$.lists.assignments.defaultSortBy").value("assignedAt"))
                .andExpect(jsonPath("$.limits.maxPageSize").value(100))
                .andExpect(jsonPath("$.limits.defaultPageSize").value(10))
                .andExpect(jsonPath("$.limits.maxDocumentSize").value("5 MB"))
                .andExpect(jsonPath("$.limits.maxDocumentSizeBytes").value(5242880))
                .andExpect(jsonPath("$.limits.allowedDocumentContentTypes",
                        org.hamcrest.Matchers.hasItem("application/pdf")))
                .andExpect(jsonPath("$.limits.documentExpiryWarningDays").value(30))
                .andExpect(jsonPath("$.limits.maxPhotoSize").value("2 MB"))
                .andExpect(jsonPath("$.limits.maxExportRows").value(10000))
                .andExpect(jsonPath("$.limits.maxPhotoSizeBytes").value(2097152))
                .andExpect(jsonPath("$.limits.allowedPhotoContentTypes",
                        org.hamcrest.Matchers.hasItem("image/jpeg")))
                .andExpect(jsonPath("$.limits.allowedPhotoContentTypes",
                        org.hamcrest.Matchers.not(
                                org.hamcrest.Matchers.hasItem("application/pdf"))));
    }
}
