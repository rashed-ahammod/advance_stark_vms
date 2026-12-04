package com.example.stark_group_vms.dto;

import com.example.stark_group_vms.enums.AlertSeverity;
import com.example.stark_group_vms.enums.AlertType;

/**
 * How the alerts feed is narrowed. Both null means the whole feed.
 *
 * <p>There is no {@code vehicleId} here on purpose: everything a client could ask
 * about one vehicle, it already has from that vehicle's own documents and
 * maintenance lists. This feed exists to answer the opposite question - what, in
 * the whole fleet, needs attention.
 *
 * @param severity only {@code CRITICAL} or only {@code WARNING}
 * @param type one kind of alert, for a screen that shows only paperwork or only services
 */
public record AlertFilter(
        AlertSeverity severity,
        AlertType type
) {
}
