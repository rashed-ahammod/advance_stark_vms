package com.example.stark_group_vms.dto;

import com.example.stark_group_vms.entity.VehicleDocument;
import com.example.stark_group_vms.enums.DocumentType;

import java.time.LocalDate;
import java.time.LocalDateTime;

/** A document's description. The bytes are fetched separately, from the file endpoint. */
public record VehicleDocumentResponse(
        Long id,
        Long vehicleId,
        DocumentType documentType,
        String documentNumber,
        LocalDate issueDate,
        LocalDate expiryDate,
        String fileName,
        String contentType,
        Long fileSize,
        String notes,
        LocalDateTime uploadedAt,
        LocalDateTime updatedAt
) {
    public static VehicleDocumentResponse from(VehicleDocument document) {
        return new VehicleDocumentResponse(
                document.getId(),
                document.getVehicle().getId(),
                document.getDocumentType(),
                document.getDocumentNumber(),
                document.getIssueDate(),
                document.getExpiryDate(),
                document.getFileName(),
                document.getContentType(),
                document.getFileSize(),
                document.getNotes(),
                document.getUploadedAt(),
                document.getUpdatedAt()
        );
    }
}
