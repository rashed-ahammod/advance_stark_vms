package com.example.stark_group_vms.dto;

import com.example.stark_group_vms.enums.DocumentExpiryStatus;
import com.example.stark_group_vms.enums.DocumentType;

/**
 * The narrowing a fleet-wide document list may carry.
 *
 * <p>{@code archived} is the one field here that is not optional: it is a
 * primitive, false by default, so a list shows the current papers unless it is
 * asked for the archive. Every other filter does nothing when absent. The
 * asymmetry is deliberate - a paper that was deliberately replaced should not keep
 * appearing in the list of papers that need attention.
 */
public record DocumentFilter(
        String search,
        DocumentType documentType,
        DocumentExpiryStatus expiryStatus,
        Long vehicleId,
        boolean archived
) {
}
