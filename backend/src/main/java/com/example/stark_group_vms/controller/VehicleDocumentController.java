package com.example.stark_group_vms.controller;

import com.example.stark_group_vms.dto.DocumentDownload;
import com.example.stark_group_vms.dto.PagedResponse;
import com.example.stark_group_vms.dto.VehicleDocumentResponse;
import com.example.stark_group_vms.entity.VehicleDocument;
import com.example.stark_group_vms.enums.DocumentType;
import com.example.stark_group_vms.service.VehicleDocumentService;
import jakarta.validation.Valid;
import org.springframework.format.annotation.DateTimeFormat;
import org.springframework.http.ContentDisposition;
import org.springframework.http.HttpHeaders;
import org.springframework.http.HttpStatus;
import org.springframework.http.MediaType;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.DeleteMapping;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.PutMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.RequestPart;
import org.springframework.web.bind.annotation.RestController;
import org.springframework.web.multipart.MultipartFile;

import java.nio.charset.StandardCharsets;
import java.time.LocalDate;

/**
 * Documents are a sub-resource of a vehicle: every path is scoped by vehicle id,
 * so a document can only be reached through the vehicle that owns it.
 */
@RestController
@RequestMapping("/api/vehicles/{vehicleId}/documents")
public class VehicleDocumentController {

    private final VehicleDocumentService vehicleDocumentService;

    public VehicleDocumentController(VehicleDocumentService vehicleDocumentService) {
        this.vehicleDocumentService = vehicleDocumentService;
    }

    @GetMapping
    public ResponseEntity<PagedResponse<VehicleDocumentResponse>> getDocuments(
            @PathVariable Long vehicleId,
            @RequestParam(defaultValue = "0") int page,
            @RequestParam(defaultValue = "10") int size,
            @RequestParam(defaultValue = "false") boolean archived) {
        return ResponseEntity.ok(PagedResponse.from(
                vehicleDocumentService.getDocuments(vehicleId, page, size, archived)));
    }

    @GetMapping("/{documentId}")
    public ResponseEntity<VehicleDocumentResponse> getDocument(
            @PathVariable Long vehicleId,
            @PathVariable Long documentId) {
        return ResponseEntity.ok(vehicleDocumentService.getDocument(vehicleId, documentId));
    }

    /** Streams the stored bytes back under their original name. */
    @GetMapping("/{documentId}/file")
    public ResponseEntity<byte[]> downloadDocument(
            @PathVariable Long vehicleId,
            @PathVariable Long documentId) {
        DocumentDownload download = vehicleDocumentService.download(vehicleId, documentId);

        // Built rather than concatenated so a non-ASCII file name is encoded the way
        // RFC 6266 requires instead of corrupting the header.
        ContentDisposition disposition = ContentDisposition.attachment()
                .filename(download.fileName(), StandardCharsets.UTF_8)
                .build();

        return ResponseEntity.ok()
                .header(HttpHeaders.CONTENT_DISPOSITION, disposition.toString())
                .contentType(MediaType.parseMediaType(download.contentType()))
                .contentLength(download.content().length)
                .body(download.content());
    }

    /**
     * The file arrives as {@code file}; the description arrives as ordinary form
     * fields beside it, so the whole document is created in one request.
     */
    @PostMapping(consumes = MediaType.MULTIPART_FORM_DATA_VALUE)
    public ResponseEntity<VehicleDocumentResponse> uploadDocument(
            @PathVariable Long vehicleId,
            @RequestPart("file") MultipartFile file,
            @RequestParam DocumentType documentType,
            @RequestParam(required = false) String documentNumber,
            @RequestParam(required = false)
            @DateTimeFormat(iso = DateTimeFormat.ISO.DATE) LocalDate issueDate,
            @RequestParam(required = false)
            @DateTimeFormat(iso = DateTimeFormat.ISO.DATE) LocalDate expiryDate,
            @RequestParam(required = false) String notes) {

        VehicleDocument details = new VehicleDocument();
        details.setDocumentType(documentType);
        details.setDocumentNumber(documentNumber);
        details.setIssueDate(issueDate);
        details.setExpiryDate(expiryDate);
        details.setNotes(notes);

        VehicleDocumentResponse created =
                vehicleDocumentService.createDocument(vehicleId, details, file);
        return ResponseEntity.status(HttpStatus.CREATED).body(created);
    }

    /**
     * Renewal: the replacement file and its dates, with no {@code documentType} -
     * it is the same kind of paper as the one being replaced, and is taken from it.
     */
    @PostMapping(path = "/{documentId}/renew", consumes = MediaType.MULTIPART_FORM_DATA_VALUE)
    public ResponseEntity<VehicleDocumentResponse> renewDocument(
            @PathVariable Long vehicleId,
            @PathVariable Long documentId,
            @RequestPart("file") MultipartFile file,
            @RequestParam(required = false) String documentNumber,
            @RequestParam(required = false)
            @DateTimeFormat(iso = DateTimeFormat.ISO.DATE) LocalDate issueDate,
            @RequestParam(required = false)
            @DateTimeFormat(iso = DateTimeFormat.ISO.DATE) LocalDate expiryDate,
            @RequestParam(required = false) String notes) {

        VehicleDocument details = new VehicleDocument();
        details.setDocumentNumber(documentNumber);
        details.setIssueDate(issueDate);
        details.setExpiryDate(expiryDate);
        details.setNotes(notes);

        VehicleDocumentResponse renewal =
                vehicleDocumentService.renewDocument(vehicleId, documentId, details, file);
        return ResponseEntity.status(HttpStatus.CREATED).body(renewal);
    }

    @PutMapping("/{documentId}")
    public ResponseEntity<VehicleDocumentResponse> updateDocument(
            @PathVariable Long vehicleId,
            @PathVariable Long documentId,
            @Valid @RequestBody VehicleDocument document) {
        return ResponseEntity.ok(
                vehicleDocumentService.updateDocument(vehicleId, documentId, document));
    }

    @DeleteMapping("/{documentId}")
    public ResponseEntity<Void> deleteDocument(
            @PathVariable Long vehicleId,
            @PathVariable Long documentId) {
        vehicleDocumentService.deleteDocument(vehicleId, documentId);
        return ResponseEntity.noContent().build();
    }
}
