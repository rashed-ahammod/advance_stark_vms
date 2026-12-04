package com.example.stark_group_vms.dto;

import java.time.LocalDate;

/**
 * The optional narrowing an assignment history may carry. Every field is
 * nullable, and a null one does not narrow anything, so the same object asks for
 * one vehicle's history, one driver's, or the whole fleet's.
 *
 * <p>{@code active} true returns the spells still running - which is the fleet's
 * current assignments - and false returns the finished ones.
 */
public record AssignmentFilter(
        String search,
        Long vehicleId,
        Long driverId,
        Boolean active,
        LocalDate from,
        LocalDate to
) {
}
