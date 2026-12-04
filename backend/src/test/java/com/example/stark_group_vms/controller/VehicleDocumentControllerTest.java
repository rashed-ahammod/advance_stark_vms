package com.example.stark_group_vms.controller;

import com.example.stark_group_vms.dto.DocumentDownload;
import com.example.stark_group_vms.dto.VehicleDocumentResponse;
import com.example.stark_group_vms.entity.VehicleDocument;
import com.example.stark_group_vms.enums.DocumentExpiryStatus;
import com.example.stark_group_vms.enums.DocumentType;
import com.example.stark_group_vms.exception.GlobalExceptionHandler;
import com.example.stark_group_vms.exception.ResourceInUseException;
import com.example.stark_group_vms.exception.ResourceNotFoundException;
import com.example.stark_group_vms.service.VehicleDocumentService;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.mockito.ArgumentCaptor;
import org.springframework.data.domain.Page;
import org.springframework.data.domain.PageImpl;
import org.springframework.data.domain.PageRequest;
import org.springframework.http.MediaType;
import org.springframework.mock.web.MockMultipartFile;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.setup.MockMvcBuilders;

import java.nio.charset.StandardCharsets;
import java.time.LocalDate;
import java.time.LocalDateTime;
import java.util.List;

import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.Mockito.doNothing;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.delete;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.multipart;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.put;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.content;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.header;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

class VehicleDocumentControllerTest {

    private MockMvc mockMvc;
    private VehicleDocumentService vehicleDocumentService;

    @BeforeEach
    void setUp() {
        vehicleDocumentService = mock(VehicleDocumentService.class);
        VehicleDocumentController controller =
                new VehicleDocumentController(vehicleDocumentService);
        mockMvc = MockMvcBuilders.standaloneSetup(controller)
                .setControllerAdvice(new GlobalExceptionHandler())
                .build();
    }

    private VehicleDocumentResponse sampleDocument() {
        return new VehicleDocumentResponse(
                5L,
                1L,
                "DHA-METRO-GA-12-3456",
                DocumentType.INSURANCE,
                "INS-2026-0001",
                LocalDate.of(2026, 1, 1),
                LocalDate.of(2027, 1, 1),
                DocumentExpiryStatus.VALID,
                365L,
                "insurance.pdf",
                "application/pdf",
                24_576L,
                "Comprehensive cover",
                false,
                null,
                LocalDateTime.now(),
                LocalDateTime.now()
        );
    }

    /** The paper this one replaced: archived, and pointing at its replacement. */
    private VehicleDocumentResponse archivedDocument() {
        return new VehicleDocumentResponse(
                4L,
                1L,
                "DHA-METRO-GA-12-3456",
                DocumentType.INSURANCE,
                "INS-2025-0001",
                LocalDate.of(2025, 1, 1),
                LocalDate.of(2026, 1, 1),
                DocumentExpiryStatus.EXPIRED,
                -338L,
                "insurance-2025.pdf",
                "application/pdf",
                20_480L,
                null,
                true,
                5L,
                LocalDateTime.now(),
                LocalDateTime.now()
        );
    }

    private MockMultipartFile pdf() {
        return new MockMultipartFile("file", "insurance.pdf", "application/pdf",
                "%PDF-1.4 fake".getBytes(StandardCharsets.UTF_8));
    }

    @Test
    void getDocuments_returnsPagedResponseJson() throws Exception {
        Page<VehicleDocumentResponse> page =
                new PageImpl<>(List.of(sampleDocument()), PageRequest.of(0, 10), 1);
        when(vehicleDocumentService.getDocuments(1L, 0, 10, false)).thenReturn(page);

        mockMvc.perform(get("/api/vehicles/1/documents"))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.content[0].id").value(5))
                .andExpect(jsonPath("$.content[0].vehicleId").value(1))
                .andExpect(jsonPath("$.content[0].documentType").value("INSURANCE"))
                .andExpect(jsonPath("$.content[0].fileName").value("insurance.pdf"))
                .andExpect(jsonPath("$.content[0].expiryStatus").value("VALID"))
                .andExpect(jsonPath("$.content[0].daysUntilExpiry").value(365))
                .andExpect(jsonPath("$.hasNext").value(false))
                .andExpect(jsonPath("$.totalElements").value(1));
    }

    @Test
    void getDocument_notFound_returns404() throws Exception {
        when(vehicleDocumentService.getDocument(1L, 99L))
                .thenThrow(new ResourceNotFoundException("Document not found with id: 99"));

        mockMvc.perform(get("/api/vehicles/1/documents/99"))
                .andExpect(status().isNotFound())
                .andExpect(jsonPath("$.message").value("Document not found with id: 99"));
    }

    @Test
    void uploadDocument_valid_returns201() throws Exception {
        when(vehicleDocumentService.createDocument(eq(1L), any(VehicleDocument.class), any()))
                .thenReturn(sampleDocument());

        mockMvc.perform(multipart("/api/vehicles/1/documents")
                        .file(pdf())
                        .param("documentType", "INSURANCE")
                        .param("documentNumber", "INS-2026-0001")
                        .param("issueDate", "2026-01-01")
                        .param("expiryDate", "2027-01-01")
                        .param("notes", "Comprehensive cover"))
                .andExpect(status().isCreated())
                .andExpect(jsonPath("$.id").value(5))
                .andExpect(jsonPath("$.expiryDate").value("2027-01-01"));
    }

    @Test
    void uploadDocument_withoutDocumentType_returns400() throws Exception {
        mockMvc.perform(multipart("/api/vehicles/1/documents").file(pdf()))
                .andExpect(status().isBadRequest())
                .andExpect(jsonPath("$.status").value(400))
                .andExpect(jsonPath("$.errors.documentType").value(
                        "Required parameter 'documentType' is missing"));
    }

    @Test
    void uploadDocument_unknownDocumentType_returns400WithAllowedValues() throws Exception {
        mockMvc.perform(multipart("/api/vehicles/1/documents")
                        .file(pdf())
                        .param("documentType", "WARRANTY"))
                .andExpect(status().isBadRequest())
                .andExpect(jsonPath("$.message").value(
                        org.hamcrest.Matchers.containsString("Allowed values: REGISTRATION")));
    }

    @Test
    void uploadDocument_unsupportedFileType_returns400() throws Exception {
        when(vehicleDocumentService.createDocument(eq(1L), any(VehicleDocument.class), any()))
                .thenThrow(new IllegalArgumentException("Unsupported file type 'text/plain'. "
                        + "Allowed values: application/pdf, image/jpeg, image/png"));

        mockMvc.perform(multipart("/api/vehicles/1/documents")
                        .file(new MockMultipartFile("file", "notes.txt", "text/plain",
                                "hello".getBytes(StandardCharsets.UTF_8)))
                        .param("documentType", "OTHER"))
                .andExpect(status().isBadRequest())
                .andExpect(jsonPath("$.message").value(
                        org.hamcrest.Matchers.containsString("Unsupported file type")));
    }

    @Test
    void uploadDocument_fileTooLarge_returns400() throws Exception {
        when(vehicleDocumentService.createDocument(eq(1L), any(VehicleDocument.class), any()))
                .thenThrow(new IllegalArgumentException("File is larger than the 5 MB limit"));

        mockMvc.perform(multipart("/api/vehicles/1/documents")
                        .file(pdf())
                        .param("documentType", "REGISTRATION"))
                .andExpect(status().isBadRequest())
                .andExpect(jsonPath("$.message").value("File is larger than the 5 MB limit"));
    }

    @Test
    void uploadDocument_withoutAFile_returns400() throws Exception {
        mockMvc.perform(multipart("/api/vehicles/1/documents")
                        .param("documentType", "REGISTRATION"))
                .andExpect(status().isBadRequest())
                .andExpect(jsonPath("$.status").value(400))
                .andExpect(jsonPath("$.errors.file").value("Required file part 'file' is missing"));
    }

    @Test
    void downloadDocument_returnsBytesAsAnAttachment() throws Exception {
        byte[] bytes = "%PDF-1.4 fake".getBytes(StandardCharsets.UTF_8);
        when(vehicleDocumentService.download(1L, 5L))
                .thenReturn(new DocumentDownload("insurance.pdf", "application/pdf", bytes));

        mockMvc.perform(get("/api/vehicles/1/documents/5/file"))
                .andExpect(status().isOk())
                .andExpect(content().contentType(MediaType.APPLICATION_PDF))
                .andExpect(header().string("Content-Disposition",
                        org.hamcrest.Matchers.containsString("attachment")))
                .andExpect(header().string("Content-Disposition",
                        org.hamcrest.Matchers.containsString("insurance.pdf")))
                .andExpect(content().bytes(bytes));
    }

    @Test
    void updateDocument_valid_returns200() throws Exception {
        when(vehicleDocumentService.updateDocument(eq(1L), eq(5L), any(VehicleDocument.class)))
                .thenReturn(sampleDocument());

        String payload = """
                {
                  "documentType": "INSURANCE",
                  "documentNumber": "INS-2026-0001",
                  "issueDate": "2026-01-01",
                  "expiryDate": "2027-01-01",
                  "notes": "Comprehensive cover"
                }
                """;

        mockMvc.perform(put("/api/vehicles/1/documents/5")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(payload))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.documentNumber").value("INS-2026-0001"));
    }

    @Test
    void updateDocument_withoutDocumentType_returns400() throws Exception {
        String payload = """
                {
                  "documentNumber": "INS-2026-0001"
                }
                """;

        mockMvc.perform(put("/api/vehicles/1/documents/5")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(payload))
                .andExpect(status().isBadRequest())
                .andExpect(jsonPath("$.errors.documentType").value("Document type is required"));
    }

    @Test
    void updateDocument_expiryBeforeIssue_returns400() throws Exception {
        when(vehicleDocumentService.updateDocument(eq(1L), eq(5L), any(VehicleDocument.class)))
                .thenThrow(new IllegalArgumentException(
                        "Expiry date must not be before the issue date"));

        String payload = """
                {
                  "documentType": "INSURANCE",
                  "issueDate": "2027-01-01",
                  "expiryDate": "2026-01-01"
                }
                """;

        mockMvc.perform(put("/api/vehicles/1/documents/5")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(payload))
                .andExpect(status().isBadRequest())
                .andExpect(jsonPath("$.message").value(
                        "Expiry date must not be before the issue date"));
    }

    @Test
    void deleteDocument_returns204() throws Exception {
        doNothing().when(vehicleDocumentService).deleteDocument(1L, 5L);

        mockMvc.perform(delete("/api/vehicles/1/documents/5"))
                .andExpect(status().isNoContent());
    }

    @Test
    void renewDocument_valid_returns201WithTheNewPaper() throws Exception {
        when(vehicleDocumentService.renewDocument(eq(1L), eq(4L), any(VehicleDocument.class),
                any())).thenReturn(sampleDocument());

        mockMvc.perform(multipart("/api/vehicles/1/documents/4/renew")
                        .file(pdf())
                        .param("documentNumber", "INS-2026-0001")
                        .param("issueDate", "2026-01-01")
                        .param("expiryDate", "2027-01-01"))
                .andExpect(status().isCreated())
                .andExpect(jsonPath("$.id").value(5))
                .andExpect(jsonPath("$.archived").value(false))
                .andExpect(jsonPath("$.expiryDate").value("2027-01-01"));
    }

    /** The kind of paper comes from the one being replaced, so it is not a part. */
    @Test
    void renewDocument_doesNotTakeADocumentType() throws Exception {
        when(vehicleDocumentService.renewDocument(eq(1L), eq(4L), any(VehicleDocument.class),
                any())).thenReturn(sampleDocument());
        ArgumentCaptor<VehicleDocument> details =
                ArgumentCaptor.forClass(VehicleDocument.class);

        mockMvc.perform(multipart("/api/vehicles/1/documents/4/renew")
                        .file(pdf())
                        .param("documentType", "REGISTRATION"))
                .andExpect(status().isCreated());

        verify(vehicleDocumentService).renewDocument(eq(1L), eq(4L), details.capture(), any());
        org.junit.jupiter.api.Assertions.assertNull(details.getValue().getDocumentType(),
                "a documentType sent to renew must be ignored, not honoured");
    }

    @Test
    void renewDocument_withoutAFile_returns400() throws Exception {
        mockMvc.perform(multipart("/api/vehicles/1/documents/4/renew"))
                .andExpect(status().isBadRequest())
                .andExpect(jsonPath("$.message")
                        .value("Required file part 'file' is missing"));
    }

    @Test
    void renewDocument_anAlreadyRenewedPaper_returns409() throws Exception {
        when(vehicleDocumentService.renewDocument(eq(1L), eq(4L), any(VehicleDocument.class),
                any())).thenThrow(new ResourceInUseException(
                        "Document 4 was already renewed by document 5; renew that one instead"));

        mockMvc.perform(multipart("/api/vehicles/1/documents/4/renew").file(pdf()))
                .andExpect(status().isConflict())
                .andExpect(jsonPath("$.message").value(
                        "Document 4 was already renewed by document 5; renew that one instead"));
    }

    @Test
    void renewDocument_forAMissingDocument_returns404() throws Exception {
        when(vehicleDocumentService.renewDocument(eq(1L), eq(99L), any(VehicleDocument.class),
                any())).thenThrow(new ResourceNotFoundException("Document not found with id: 99"));

        mockMvc.perform(multipart("/api/vehicles/1/documents/99/renew").file(pdf()))
                .andExpect(status().isNotFound());
    }

    /** Omitting the parameter must ask for the current papers, not for everything. */
    @Test
    void getDocuments_withoutTheArchivedParameter_asksForCurrentPapers() throws Exception {
        Page<VehicleDocumentResponse> page =
                new PageImpl<>(List.of(sampleDocument()), PageRequest.of(0, 10), 1);
        when(vehicleDocumentService.getDocuments(1L, 0, 10, false)).thenReturn(page);

        mockMvc.perform(get("/api/vehicles/1/documents"))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.content[0].archived").value(false));

        verify(vehicleDocumentService).getDocuments(1L, 0, 10, false);
    }

    @Test
    void getDocuments_archived_returnsTheReplacedPapersPointingAtTheirReplacement()
            throws Exception {
        Page<VehicleDocumentResponse> page =
                new PageImpl<>(List.of(archivedDocument()), PageRequest.of(0, 10), 1);
        when(vehicleDocumentService.getDocuments(1L, 0, 10, true)).thenReturn(page);

        mockMvc.perform(get("/api/vehicles/1/documents").param("archived", "true"))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.content[0].id").value(4))
                .andExpect(jsonPath("$.content[0].archived").value(true))
                .andExpect(jsonPath("$.content[0].supersededById").value(5))
                // An archived paper still reports the truth about its own date.
                .andExpect(jsonPath("$.content[0].expiryStatus").value("EXPIRED"));
    }
}
