package com.example.stark_group_vms.dto;

import com.example.stark_group_vms.enums.DocumentExpiryStatus;
import com.example.stark_group_vms.enums.DriverStatus;

/**
 * The optional narrowing a driver list request may carry. See {@link VehicleFilter}.
 *
 * <p>{@code licenceExpiryStatus} is derived from the licence date rather than
 * stored, so it is translated into a date comparison in the specification.
 * {@code assigned} says whether a vehicle is assigned to the driver; null does not
 * narrow, so the dashboard's assigned and unassigned counts are each one request
 * away from the list behind them.
 */
public record DriverFilter(
        String search,
        DriverStatus status,
        DocumentExpiryStatus licenceExpiryStatus,
        Boolean assigned
) {
}
