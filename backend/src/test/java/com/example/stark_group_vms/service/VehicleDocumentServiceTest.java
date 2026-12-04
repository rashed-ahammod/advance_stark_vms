package com.example.stark_group_vms.service;

import com.example.stark_group_vms.config.DocumentProperties;
import com.example.stark_group_vms.config.StorageProperties;
import com.example.stark_group_vms.dto.VehicleDocumentResponse;
import com.example.stark_group_vms.entity.Vehicle;
import com.example.stark_group_vms.entity.VehicleDocument;
import com.example.stark_group_vms.enums.DocumentType;
import com.example.stark_group_vms.exception.ResourceInUseException;
import com.example.stark_group_vms.repository.VehicleDocumentFileRepository;
import com.example.stark_group_vms.repository.VehicleDocumentRepository;
import com.example.stark_group_vms.repository.VehicleRepository;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.mockito.ArgumentCaptor;
import org.springframework.data.domain.Page;
import org.springframework.data.domain.PageImpl;
import org.springframework.data.domain.Pageable;
import org.springframework.mock.web.MockMultipartFile;
import org.springframework.web.multipart.MultipartFile;

import java.nio.charset.StandardCharsets;
import java.time.LocalDate;
import java.util.List;
import java.util.Optional;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertNull;
import static org.junit.jupiter.api.Assertions.assertSame;
import static org.junit.jupiter.api.Assertions.assertThrows;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.anyLong;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.never;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;

/**
 * Renewal and the archive. These rules decide which papers the fleet is judged
 * on, and none of them are visible from the controller, which sees a finished
 * response.
 */
class VehicleDocumentServiceTest {

    private VehicleDocumentRepository documentRepository;
    private VehicleDocumentFileRepository fileRepository;
    private VehicleRepository vehicleRepository;
    private VehicleDocumentService service;

    private Vehicle vehicle;

    @BeforeEach
    void setUp() {
        documentRepository = mock(VehicleDocumentRepository.class);
        fileRepository = mock(VehicleDocumentFileRepository.class);
        vehicleRepository = mock(VehicleRepository.class);
        service = new VehicleDocumentService(documentRepository, fileRepository,
                vehicleRepository, new StorageProperties(), new DocumentProperties());

        vehicle = new Vehicle();
        vehicle.setId(1L);
        vehicle.setVehicleNumber("DHA-METRO-GA-12-3456");
        when(vehicleRepository.findById(1L)).thenReturn(Optional.of(vehicle));
        when(documentRepository.save(any(VehicleDocument.class)))
                .thenAnswer(invocation -> invocation.getArgument(0));
    }

    /** The insurance currently on file, which a renewal will replace. */
    private VehicleDocument storedDocument(Long id) {
        VehicleDocument document = new VehicleDocument();
        document.setId(id);
        document.setVehicle(vehicle);
        document.setDocumentType(DocumentType.INSURANCE);
        document.setExpiryDate(LocalDate.now().minusDays(5));
        document.setFileName("insurance-2025.pdf");
        document.setContentType("application/pdf");
        document.setFileSize(1024L);
        when(documentRepository.findByIdAndVehicleId(id, 1L)).thenReturn(Optional.of(document));
        return document;
    }

    private MultipartFile pdf() {
        return new MockMultipartFile("file", "insurance-2026.pdf", "application/pdf",
                "%PDF-1.4 fake".getBytes(StandardCharsets.UTF_8));
    }

    private VehicleDocument renewalDetails(LocalDate expiry) {
        VehicleDocument details = new VehicleDocument();
        details.setDocumentNumber("INS-2026-0001");
        details.setExpiryDate(expiry);
        return details;
    }

    @Test
    void renewDocument_marksTheOldPaperAsSupersededByTheNewOne() {
        VehicleDocument existing = storedDocument(4L);

        VehicleDocumentResponse renewal = service.renewDocument(1L, 4L,
                renewalDetails(LocalDate.now().plusYears(1)), pdf());

        assertEquals(LocalDate.now().plusYears(1), renewal.expiryDate());
        // The old paper now points at the new one, which is what takes it out of
        // every list and count that asks what needs attention.
        org.junit.jupiter.api.Assertions.assertNotNull(existing.getSupersededBy());
        assertEquals("insurance-2026.pdf", existing.getSupersededBy().getFileName());
    }

    /** A renewal is the same kind of paper; the type is never asked for again. */
    @Test
    void renewDocument_inheritsTheDocumentTypeFromThePaperItReplaces() {
        VehicleDocument existing = storedDocument(4L);
        VehicleDocument details = renewalDetails(LocalDate.now().plusYears(1));
        details.setDocumentType(DocumentType.REGISTRATION);

        VehicleDocumentResponse renewal = service.renewDocument(1L, 4L, details, pdf());

        assertEquals(DocumentType.INSURANCE, renewal.documentType());
        assertEquals(DocumentType.INSURANCE, existing.getSupersededBy().getDocumentType());
    }

    @Test
    void renewDocument_anAlreadyRenewedPaper_isRefusedAndNamesTheReplacement() {
        VehicleDocument existing = storedDocument(4L);
        VehicleDocument replacement = new VehicleDocument();
        replacement.setId(5L);
        existing.setSupersededBy(replacement);

        ResourceInUseException thrown = assertThrows(ResourceInUseException.class,
                () -> service.renewDocument(1L, 4L,
                        renewalDetails(LocalDate.now().plusYears(1)), pdf()));

        assertEquals("Document 4 was already renewed by document 5; renew that one instead",
                thrown.getMessage());
        // Nothing was stored, so a refused renewal leaves no orphan file behind.
        verify(fileRepository, never()).save(any());
    }

    @Test
    void renewDocument_aFileOfTheWrongType_isRefusedBeforeAnythingIsStored() {
        storedDocument(4L);
        MultipartFile text = new MockMultipartFile("file", "note.txt", "text/plain",
                "hello".getBytes(StandardCharsets.UTF_8));

        assertThrows(IllegalArgumentException.class, () -> service.renewDocument(1L, 4L,
                renewalDetails(LocalDate.now().plusYears(1)), text));

        verify(documentRepository, never()).save(any());
        verify(fileRepository, never()).save(any());
    }

    /**
     * Deleting a renewal has to give the vehicle back the paper the renewal
     * replaced, or it is left with an archived document and no current one at all -
     * worse than before the renewal, and invisible in every list.
     */
    @Test
    void deleteDocument_makesThePaperItReplacedCurrentAgain() {
        storedDocument(5L);
        VehicleDocument predecessor = new VehicleDocument();
        predecessor.setId(4L);
        VehicleDocument replacement = new VehicleDocument();
        replacement.setId(5L);
        predecessor.setSupersededBy(replacement);
        when(documentRepository.findBySupersededById(5L)).thenReturn(List.of(predecessor));

        service.deleteDocument(1L, 5L);

        assertNull(predecessor.getSupersededBy(), "the older paper must become current again");
        verify(documentRepository).saveAll(List.of(predecessor));
        // Flushed before the delete, so the self foreign key is already clear.
        verify(documentRepository).flush();
        verify(fileRepository).deleteById(5L);
    }

    @Test
    void deleteDocument_thatReplacedNothing_touchesNoOtherRow() {
        storedDocument(5L);
        when(documentRepository.findBySupersededById(5L)).thenReturn(List.of());

        service.deleteDocument(1L, 5L);

        verify(documentRepository, never()).saveAll(any());
        verify(documentRepository, never()).flush();
    }

    @Test
    void getDocuments_asksForCurrentPapersUnlessTheArchiveIsRequested() {
        Page<VehicleDocument> empty = new PageImpl<>(List.of());
        when(documentRepository.findByVehicleIdAndSupersededByIsNull(eq(1L), any()))
                .thenReturn(empty);
        when(documentRepository.findByVehicleIdAndSupersededByIsNotNull(eq(1L), any()))
                .thenReturn(empty);

        service.getDocuments(1L, 0, 10, false);
        verify(documentRepository).findByVehicleIdAndSupersededByIsNull(eq(1L), any());
        verify(documentRepository, never()).findByVehicleIdAndSupersededByIsNotNull(eq(1L), any());

        service.getDocuments(1L, 0, 10, true);
        verify(documentRepository).findByVehicleIdAndSupersededByIsNotNull(eq(1L), any());
    }

    /**
     * A vehicle's documents point at each other through renewals, so the references
     * have to be cleared before the rows go or the self foreign key refuses it.
     */
    @Test
    void deleteAllForVehicle_clearsTheRenewalReferencesBeforeDeleting() {
        VehicleDocument archived = new VehicleDocument();
        archived.setId(4L);
        VehicleDocument current = new VehicleDocument();
        current.setId(5L);
        archived.setSupersededBy(current);
        when(documentRepository.findByVehicleId(eq(1L), any(Pageable.class)))
                .thenReturn(new PageImpl<>(List.of(archived, current)));

        service.deleteAllForVehicle(1L);

        assertNull(archived.getSupersededBy());
        verify(documentRepository).flush();
        ArgumentCaptor<List<Long>> ids = ArgumentCaptor.captor();
        verify(fileRepository).deleteByIdIn(ids.capture());
        assertEquals(List.of(4L, 5L), ids.getValue());
        verify(documentRepository).deleteByVehicleId(1L);
    }

    @Test
    void deleteAllForVehicle_withNoDocuments_doesNothing() {
        when(documentRepository.findByVehicleId(eq(1L), any(Pageable.class)))
                .thenReturn(new PageImpl<>(List.of()));

        service.deleteAllForVehicle(1L);

        verify(fileRepository, never()).deleteByIdIn(any());
        verify(documentRepository, never()).deleteByVehicleId(anyLong());
    }

    @Test
    void renewDocument_keepsTheReplacementOnTheSameVehicle() {
        storedDocument(4L);

        service.renewDocument(1L, 4L, renewalDetails(LocalDate.now().plusYears(1)), pdf());

        ArgumentCaptor<VehicleDocument> saved = ArgumentCaptor.captor();
        verify(documentRepository, org.mockito.Mockito.atLeastOnce()).save(saved.capture());
        assertSame(vehicle, saved.getAllValues().get(0).getVehicle());
    }
}
