package com.example.stark_group_vms.enums;

import org.junit.jupiter.api.Test;

import java.time.LocalDate;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertTrue;

class DocumentExpiryStatusTest {

    private static final LocalDate TODAY = LocalDate.of(2026, 12, 4);
    private static final int WARNING_DAYS = 30;

    private DocumentExpiryStatus statusOn(LocalDate expiry) {
        return DocumentExpiryStatus.of(expiry, TODAY, WARNING_DAYS);
    }

    @Test
    void noExpiryDateNeverLapses() {
        assertEquals(DocumentExpiryStatus.NO_EXPIRY, statusOn(null));
    }

    @Test
    void yesterdayHasExpired() {
        assertEquals(DocumentExpiryStatus.EXPIRED, statusOn(TODAY.minusDays(1)));
    }

    /** The expiry date is the last valid day, so today is still only a warning. */
    @Test
    void todayIsExpiringSoonNotExpired() {
        assertEquals(DocumentExpiryStatus.EXPIRING_SOON, statusOn(TODAY));
    }

    @Test
    void theLastDayOfTheWindowIsStillExpiringSoon() {
        assertEquals(DocumentExpiryStatus.EXPIRING_SOON,
                statusOn(TODAY.plusDays(WARNING_DAYS)));
    }

    @Test
    void oneDayPastTheWindowIsValid() {
        assertEquals(DocumentExpiryStatus.VALID, statusOn(TODAY.plusDays(WARNING_DAYS + 1)));
    }

    @Test
    void aShorterWindowMovesTheBoundary() {
        assertEquals(DocumentExpiryStatus.VALID,
                DocumentExpiryStatus.of(TODAY.plusDays(10), TODAY, 7));
        assertEquals(DocumentExpiryStatus.EXPIRING_SOON,
                DocumentExpiryStatus.of(TODAY.plusDays(10), TODAY, 14));
    }

    @Test
    void onlyExpiredAndExpiringSoonNeedAttention() {
        assertTrue(DocumentExpiryStatus.EXPIRED.needsAttention());
        assertTrue(DocumentExpiryStatus.EXPIRING_SOON.needsAttention());
        assertFalse(DocumentExpiryStatus.VALID.needsAttention());
        assertFalse(DocumentExpiryStatus.NO_EXPIRY.needsAttention());
    }
}
