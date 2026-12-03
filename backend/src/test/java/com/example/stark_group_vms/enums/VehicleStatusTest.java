package com.example.stark_group_vms.enums;

import org.junit.jupiter.api.Test;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertTrue;

class VehicleStatusTest {

    @Test
    void availableIsTheOnlyWayOntoTheRoad() {
        assertTrue(VehicleStatus.AVAILABLE.canTransitionTo(VehicleStatus.IN_USE));
        assertFalse(VehicleStatus.MAINTENANCE.canTransitionTo(VehicleStatus.IN_USE));
        assertFalse(VehicleStatus.INACTIVE.canTransitionTo(VehicleStatus.IN_USE));
    }

    @Test
    void inUseCannotBeRetiredDirectly() {
        assertFalse(VehicleStatus.IN_USE.canTransitionTo(VehicleStatus.INACTIVE));
        assertTrue(VehicleStatus.IN_USE.canTransitionTo(VehicleStatus.AVAILABLE));
        assertTrue(VehicleStatus.IN_USE.canTransitionTo(VehicleStatus.MAINTENANCE));
    }

    @Test
    void anInactiveVehicleMayReturnOrGoToTheWorkshop() {
        assertTrue(VehicleStatus.INACTIVE.canTransitionTo(VehicleStatus.AVAILABLE));
        assertTrue(VehicleStatus.INACTIVE.canTransitionTo(VehicleStatus.MAINTENANCE));
    }

    @Test
    void stayingInTheSameStateIsAlwaysAllowed() {
        for (VehicleStatus status : VehicleStatus.values()) {
            assertTrue(status.canTransitionTo(status), status + " should accept itself");
        }
    }

    @Test
    void noStateListsItselfAsATransition() {
        for (VehicleStatus status : VehicleStatus.values()) {
            assertFalse(status.allowedTransitions().contains(status),
                    status + " should not list itself");
        }
    }

    @Test
    void availableReachesEveryOtherState() {
        assertEquals(3, VehicleStatus.AVAILABLE.allowedTransitions().size());
    }
}
