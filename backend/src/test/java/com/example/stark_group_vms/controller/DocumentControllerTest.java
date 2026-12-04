package com.example.stark_group_vms.controller;

import com.example.stark_group_vms.dto.DocumentFilter;
import com.example.stark_group_vms.dto.VehicleDocumentResponse;
import com.example.stark_group_vms.enums.DocumentExpiryStatus;
import com.example.stark_group_vms.enums.DocumentType;
import com.example.stark_group_vms.exception.GlobalExceptionHandler;
import com.example.stark_group_vms.service.VehicleDocumentService;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.mockito.ArgumentCaptor;
import org.springframework.data.domain.Page;
import org.springframework.data.domain.PageImpl;
import org.springframework.data.domain.PageRequest;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.setup.MockMvcBuilders;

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

class DocumentControllerTest {

    private MockMvc mockMvc;
    private VehicleDocumentService vehicleDocumentService;

    @BeforeEach
    void setUp() {
        vehicleDocumentService = mock(VehicleDocumentService.class);
        DocumentController controller = new DocumentController(vehicleDocumentService);
        mockMvc = MockMvcBuilders.standaloneSetup(controller)
                .setControllerAdvice(new GlobalExceptionHandler())
                .build();
    }

    private VehicleDocumentResponse expiringDocument() {
        return new VehicleDocumentResponse(
                5L,
                1L,
                "DHA-METRO-GA-12-3456",
                DocumentType.FITNESS_CERTIFICATE,
                "FIT-2026-0009",
                LocalDate.of(2025, 12, 20),
                LocalDate.of(2026, 12, 20),
                DocumentExpiryStatus.EXPIRING_SOON,
                16L,
                "fitness.pdf",
                "application/pdf",
                12_288L,
                null,
                false,
                null,
                LocalDateTime.now(),
                LocalDateTime.now()
        );
    }

    @Test
    void getDocuments_returnsFleetWideListWithVehicleAndExpiry() throws Exception {
        Page<VehicleDocumentResponse> page =
                new PageImpl<>(List.of(expiringDocument()), PageRequest.of(0, 10), 1);
        when(vehicleDocumentService.getAllDocuments(eq(0), eq(10), any(), any(),
                any(DocumentFilter.class))).thenReturn(page);

        mockMvc.perform(get("/api/documents"))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.content[0].vehicleId").value(1))
                .andExpect(jsonPath("$.content[0].vehicleNumber").value("DHA-METRO-GA-12-3456"))
                .andExpect(jsonPath("$.content[0].expiryStatus").value("EXPIRING_SOON"))
                .andExpect(jsonPath("$.content[0].daysUntilExpiry").value(16))
                .andExpect(jsonPath("$.totalElements").value(1));
    }

    @Test
    void getDocuments_passesEveryFilterToTheService() throws Exception {
        Page<VehicleDocumentResponse> page =
                new PageImpl<>(List.of(), PageRequest.of(0, 10), 0);
        ArgumentCaptor<DocumentFilter> filter = ArgumentCaptor.forClass(DocumentFilter.class);
        when(vehicleDocumentService.getAllDocuments(eq(0), eq(10), eq("expiryDate"), eq("asc"),
                filter.capture())).thenReturn(page);

        mockMvc.perform(get("/api/documents")
                        .param("search", "DHA")
                        .param("documentType", "INSURANCE")
                        .param("expiryStatus", "EXPIRED")
                        .param("vehicleId", "7")
                        .param("sortBy", "expiryDate")
                        .param("sortDir", "asc"))
                .andExpect(status().isOk());

        DocumentFilter captured = filter.getValue();
        assertEquals("DHA", captured.search());
        assertEquals(DocumentType.INSURANCE, captured.documentType());
        assertEquals(DocumentExpiryStatus.EXPIRED, captured.expiryStatus());
        assertEquals(7L, captured.vehicleId());
    }

    @Test
    void getDocuments_withoutParameters_passesAnEmptyFilter() throws Exception {
        Page<VehicleDocumentResponse> page =
                new PageImpl<>(List.of(), PageRequest.of(0, 10), 0);
        ArgumentCaptor<DocumentFilter> filter = ArgumentCaptor.forClass(DocumentFilter.class);
        when(vehicleDocumentService.getAllDocuments(eq(0), eq(10), isNull(), isNull(),
                filter.capture())).thenReturn(page);

        mockMvc.perform(get("/api/documents"))
                .andExpect(status().isOk());

        assertNull(filter.getValue().search());
        assertNull(filter.getValue().expiryStatus());
        assertNull(filter.getValue().vehicleId());
    }

    @Test
    void getDocuments_unknownExpiryStatus_returns400WithAllowedValues() throws Exception {
        mockMvc.perform(get("/api/documents").param("expiryStatus", "LAPSED"))
                .andExpect(status().isBadRequest())
                .andExpect(jsonPath("$.errors.expiryStatus").isNotEmpty())
                .andExpect(jsonPath("$.message").value(
                        org.hamcrest.Matchers.containsString(
                                "Allowed values: NO_EXPIRY, VALID, EXPIRING_SOON, EXPIRED")));
    }

    @Test
    void getDocuments_unknownSortField_returns400() throws Exception {
        when(vehicleDocumentService.getAllDocuments(eq(0), eq(10), eq("content"), any(),
                any(DocumentFilter.class)))
                .thenThrow(new IllegalArgumentException(
                        "Cannot sort by 'content'. Allowed values: expiryDate, fileName, id"));

        mockMvc.perform(get("/api/documents").param("sortBy", "content"))
                .andExpect(status().isBadRequest())
                .andExpect(jsonPath("$.message").value(
                        org.hamcrest.Matchers.containsString("Cannot sort by 'content'")));
    }

    /** Omitting the parameter must ask for the current papers, not for everything. */
    @Test
    void getDocuments_withoutTheArchivedParameter_asksForCurrentPapers() throws Exception {
        Page<VehicleDocumentResponse> page = new PageImpl<>(List.of(expiringDocument()),
                PageRequest.of(0, 10), 1);
        ArgumentCaptor<DocumentFilter> filter = ArgumentCaptor.forClass(DocumentFilter.class);
        when(vehicleDocumentService.getAllDocuments(eq(0), eq(10), any(), any(),
                filter.capture())).thenReturn(page);

        mockMvc.perform(get("/api/documents")).andExpect(status().isOk());

        org.junit.jupiter.api.Assertions.assertFalse(filter.getValue().archived());
    }

    @Test
    void getDocuments_archived_passesThatThrough() throws Exception {
        Page<VehicleDocumentResponse> page = new PageImpl<>(List.of(), PageRequest.of(0, 10), 0);
        ArgumentCaptor<DocumentFilter> filter = ArgumentCaptor.forClass(DocumentFilter.class);
        when(vehicleDocumentService.getAllDocuments(eq(0), eq(10), any(), any(),
                filter.capture())).thenReturn(page);

        mockMvc.perform(get("/api/documents").param("archived", "true"))
                .andExpect(status().isOk());

        org.junit.jupiter.api.Assertions.assertTrue(filter.getValue().archived());
    }
}
