package com.example.stark_group_vms.enums;

import java.time.LocalDate;

/**
 * Where a document stands against its expiry date. Never stored: a document that
 * was valid yesterday is expiring today without anything having written to it, so
 * the state is derived on every read from the date and the warning window.
 */
public enum DocumentExpiryStatus {

    /** The paper carries no expiry date, so it cannot lapse. */
    NO_EXPIRY,

    /** Expires beyond the warning window. */
    VALID,

    /** Expires today or within the warning window. Still valid, but needs attention. */
    EXPIRING_SOON,

    /** The expiry date has passed. */
    EXPIRED;

    /**
     * The expiry date itself counts as the last valid day, so a document expiring
     * today is EXPIRING_SOON with zero days left rather than already EXPIRED.
     */
    public static DocumentExpiryStatus of(LocalDate expiryDate, LocalDate today, int warningDays) {
        if (expiryDate == null) {
            return NO_EXPIRY;
        }
        if (expiryDate.isBefore(today)) {
            return EXPIRED;
        }
        if (expiryDate.isAfter(today.plusDays(warningDays))) {
            return VALID;
        }
        return EXPIRING_SOON;
    }

    /** True for the two states a fleet manager has to act on. */
    public boolean needsAttention() {
        return this == EXPIRED || this == EXPIRING_SOON;
    }
}
