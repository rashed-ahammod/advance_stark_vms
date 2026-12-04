package com.example.stark_group_vms.dto;

import com.example.stark_group_vms.entity.VehicleDocument;
import com.example.stark_group_vms.enums.DocumentExpiryStatus;
import com.example.stark_group_vms.enums.DocumentType;

import java.time.LocalDate;
import java.time.LocalDateTime;
import java.time.temporal.ChronoUnit;

/** A document's description. The bytes are fetched separately, from the file endpoint. */
public record VehicleDocumentResponse(
        Long id,
        Long vehicleId,
        String vehicleNumber,
        DocumentType documentType,
        String documentNumber,
        LocalDate issueDate,
        LocalDate expiryDate,
        DocumentExpiryStatus expiryStatus,
        Long daysUntilExpiry,
        String fileName,
        String contentType,
        Long fileSize,
        String notes,
        LocalDateTime uploadedAt,
        LocalDateTime updatedAt
) {
    /**
     * {@code today} is passed in rather than read here so that every document in one
     * response is judged against the same date, and so the rule can be tested
     * without waiting for a calendar day to pass.
     */
    public static VehicleDocumentResponse from(VehicleDocument document, LocalDate today,
                                               int warningDays) {
        LocalDate expiryDate = document.getExpiryDate();
        return new VehicleDocumentResponse(
                document.getId(),
                document.getVehicle().getId(),
                document.getVehicle().getVehicleNumber(),
                document.getDocumentType(),
                document.getDocumentNumber(),
                document.getIssueDate(),
                expiryDate,
                DocumentExpiryStatus.of(expiryDate, today, warningDays),
                expiryDate == null ? null : ChronoUnit.DAYS.between(today, expiryDate),
                document.getFileName(),
                document.getContentType(),
                document.getFileSize(),
                document.getNotes(),
                document.getUploadedAt(),
                document.getUpdatedAt()
        );
    }
}
