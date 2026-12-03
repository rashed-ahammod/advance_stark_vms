package com.example.stark_group_vms.enums;

import java.util.EnumSet;
import java.util.Set;

public enum VehicleStatus {
    AVAILABLE,
    IN_USE,
    MAINTENANCE,
    INACTIVE;

    /**
     * The states this one may move to. IN_USE is the guarded state: a vehicle can
     * only be put on the road from AVAILABLE, and can only come off it to
     * AVAILABLE or MAINTENANCE, so a vehicle is never retired or sent to a
     * workshop while it is still recorded as being driven.
     */
    public Set<VehicleStatus> allowedTransitions() {
        return switch (this) {
            case AVAILABLE -> EnumSet.of(IN_USE, MAINTENANCE, INACTIVE);
            case IN_USE -> EnumSet.of(AVAILABLE, MAINTENANCE);
            case MAINTENANCE -> EnumSet.of(AVAILABLE, INACTIVE);
            case INACTIVE -> EnumSet.of(AVAILABLE, MAINTENANCE);
        };
    }

    /** Staying in the current state is always permitted, so a repeat call is a no-op. */
    public boolean canTransitionTo(VehicleStatus target) {
        return this == target || allowedTransitions().contains(target);
    }
}
