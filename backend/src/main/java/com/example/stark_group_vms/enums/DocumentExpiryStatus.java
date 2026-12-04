package com.example.stark_group_vms.enums;

import java.time.LocalDate;

/**
 * Where a dated paper stands against its expiry date. Never stored: one that was
 * valid yesterday is expiring today without anything having written to it, so the
 * state is derived on every read from the date and the warning window.
 *
 * <p>Vehicle documents and driver licences both lapse the same way, so both are
 * judged here rather than each growing its own nearly identical rule.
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
        if (isExpired(expiryDate, today)) {
            return EXPIRED;
        }
        if (expiryDate.isAfter(today.plusDays(warningDays))) {
            return VALID;
        }
        return EXPIRING_SOON;
    }

    /**
     * Whether the paper has lapsed, with no warning window involved. The rule that
     * the expiry date is the last valid day lives here alone, so a caller needing
     * only a yes or no - assigning a driver, say - does not restate it.
     */
    public static boolean isExpired(LocalDate expiryDate, LocalDate today) {
        return expiryDate != null && expiryDate.isBefore(today);
    }

    /** True for the two states a fleet manager has to act on. */
    public boolean needsAttention() {
        return this == EXPIRED || this == EXPIRING_SOON;
    }
}
