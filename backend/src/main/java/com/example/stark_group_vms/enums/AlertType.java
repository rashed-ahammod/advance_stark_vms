package com.example.stark_group_vms.enums;

/**
 * What an alert is about. The client words it; the server only says which kind of
 * problem this is, for the same reason {@code GET /api/meta} carries no display
 * labels - the wording, and its translation, belongs to the screen showing it.
 */
public enum AlertType {

    /** A current vehicle document whose expiry date has passed. */
    DOCUMENT_EXPIRED,

    /** A current vehicle document expiring within the warning window. */
    DOCUMENT_EXPIRING,

    /** A driver whose licence expiry date has passed. */
    LICENCE_EXPIRED,

    /** A driver whose licence expires within the warning window. */
    LICENCE_EXPIRING,

    /** A maintenance record whose next service date has passed. */
    MAINTENANCE_OVERDUE,

    /** A maintenance record whose next service falls within the window. */
    MAINTENANCE_DUE
}
