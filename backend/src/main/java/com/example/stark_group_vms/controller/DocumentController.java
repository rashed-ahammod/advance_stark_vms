package com.example.stark_group_vms.controller;

import com.example.stark_group_vms.dto.DocumentFilter;
import com.example.stark_group_vms.dto.PagedResponse;
import com.example.stark_group_vms.dto.VehicleDocumentResponse;
import com.example.stark_group_vms.enums.DocumentExpiryStatus;
import com.example.stark_group_vms.enums.DocumentType;
import com.example.stark_group_vms.service.VehicleDocumentService;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.RestController;

/**
 * A read-only view across every vehicle's papers. Creating, changing and deleting
 * a document all stay on the vehicle it belongs to; this is only for the questions
 * that span the fleet, above all "what is about to lapse".
 */
@RestController
@RequestMapping("/api/documents")
public class DocumentController {

    private final VehicleDocumentService vehicleDocumentService;

    public DocumentController(VehicleDocumentService vehicleDocumentService) {
        this.vehicleDocumentService = vehicleDocumentService;
    }

    @GetMapping
    public ResponseEntity<PagedResponse<VehicleDocumentResponse>> getDocuments(
            @RequestParam(defaultValue = "0") int page,
            @RequestParam(defaultValue = "10") int size,
            @RequestParam(required = false) String search,
            @RequestParam(required = false) DocumentType documentType,
            @RequestParam(required = false) DocumentExpiryStatus expiryStatus,
            @RequestParam(required = false) Long vehicleId,
            @RequestParam(defaultValue = "false") boolean archived,
            @RequestParam(required = false) String sortBy,
            @RequestParam(required = false) String sortDir) {
        DocumentFilter filter =
                new DocumentFilter(search, documentType, expiryStatus, vehicleId, archived);
        return ResponseEntity.ok(PagedResponse.from(
                vehicleDocumentService.getAllDocuments(page, size, sortBy, sortDir, filter)));
    }
}
