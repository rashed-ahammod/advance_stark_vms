package com.example.stark_group_vms.dto;

import com.example.stark_group_vms.enums.DocumentExpiryStatus;
import com.example.stark_group_vms.enums.DocumentType;

/** The optional narrowing a fleet-wide document list may carry. */
public record DocumentFilter(
        String search,
        DocumentType documentType,
        DocumentExpiryStatus expiryStatus,
        Long vehicleId
) {
}
