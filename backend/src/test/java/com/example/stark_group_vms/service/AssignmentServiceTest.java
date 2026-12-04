package com.example.stark_group_vms.service;

import com.example.stark_group_vms.dto.AssignmentFilter;
import com.example.stark_group_vms.entity.Driver;
import com.example.stark_group_vms.entity.DriverAssignment;
import com.example.stark_group_vms.entity.Vehicle;
import com.example.stark_group_vms.repository.DriverAssignmentRepository;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.mockito.ArgumentCaptor;

import java.util.List;
import java.util.Optional;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertNotNull;
import static org.junit.jupiter.api.Assertions.assertNull;
import static org.junit.jupiter.api.Assertions.assertThrows;
import static org.junit.jupiter.api.Assertions.assertTrue;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.never;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;

/**
 * When a spell opens, when it closes, and when nothing should happen at all.
 * None of this is reachable from an endpoint, so these are the only tests of it.
 */
class AssignmentServiceTest {

    private DriverAssignmentRepository assignmentRepository;
    private AssignmentService assignmentService;
    private Vehicle vehicle;

    @BeforeEach
    void setUp() {
        assignmentRepository = mock(DriverAssignmentRepository.class);
        assignmentService = new AssignmentService(assignmentRepository);
        when(assignmentRepository.save(any(DriverAssignment.class)))
                .thenAnswer(invocation -> invocation.getArgument(0));

        vehicle = new Vehicle();
        vehicle.setId(1L);
        vehicle.setVehicleNumber("DHA-METRO-GA-12-3456");
    }

    private Driver driver(Long id, String name) {
        Driver driver = new Driver();
        driver.setId(id);
        driver.setFullName(name);
        return driver;
    }

    private DriverAssignment openSpell(Driver holder) {
        DriverAssignment spell = new DriverAssignment();
        spell.setId(9L);
        spell.setVehicle(vehicle);
        spell.setDriver(holder);
        spell.setDriverName(holder == null ? "Someone" : holder.getFullName());
        when(assignmentRepository.findByVehicleIdAndReleasedAtIsNull(1L))
                .thenReturn(Optional.of(spell));
        return spell;
    }

    @Test
    void assigningToAVehicleWithNoOpenSpell_opensOne() {
        when(assignmentRepository.findByVehicleIdAndReleasedAtIsNull(1L))
                .thenReturn(Optional.empty());

        assignmentService.recordAssignment(vehicle, driver(5L, "Rahim Uddin"));

        ArgumentCaptor<DriverAssignment> saved = ArgumentCaptor.captor();
        verify(assignmentRepository).save(saved.capture());
        assertEquals(5L, saved.getValue().getDriver().getId());
        assertEquals("Rahim Uddin", saved.getValue().getDriverName());
        assertNull(saved.getValue().getReleasedAt(), "a new spell is open");
    }

    @Test
    void assigningADifferentDriver_closesTheOldSpellAndOpensANewOne() {
        DriverAssignment previous = openSpell(driver(5L, "Rahim Uddin"));

        assignmentService.recordAssignment(vehicle, driver(6L, "Karim Mia"));

        assertNotNull(previous.getReleasedAt(), "the previous spell must be closed");
        ArgumentCaptor<DriverAssignment> saved = ArgumentCaptor.captor();
        verify(assignmentRepository, org.mockito.Mockito.times(2)).save(saved.capture());
        DriverAssignment opened = saved.getAllValues().get(1);
        assertEquals(6L, opened.getDriver().getId());
        assertNull(opened.getReleasedAt());
    }

    /**
     * Re-assigning the driver who already holds the vehicle is a no-op at the
     * endpoint, so it must be one here: otherwise one continuous stretch of driving
     * would read as a change of hands.
     */
    @Test
    void reAssigningTheSameDriver_changesNothing() {
        Driver holder = driver(5L, "Rahim Uddin");
        DriverAssignment previous = openSpell(holder);

        assignmentService.recordAssignment(vehicle, driver(5L, "Rahim Uddin"));

        assertNull(previous.getReleasedAt(), "the running spell must not be cut in two");
        verify(assignmentRepository, never()).save(any(DriverAssignment.class));
    }

    @Test
    void releasing_closesTheOpenSpell() {
        DriverAssignment previous = openSpell(driver(5L, "Rahim Uddin"));

        assignmentService.recordRelease(1L);

        assertNotNull(previous.getReleasedAt());
        verify(assignmentRepository).save(previous);
    }

    /** A vehicle assigned before this history existed has no open spell. */
    @Test
    void releasingAVehicleWithNoOpenSpell_doesNothing() {
        when(assignmentRepository.findByVehicleIdAndReleasedAtIsNull(1L))
                .thenReturn(Optional.empty());

        assignmentService.recordRelease(1L);

        verify(assignmentRepository, never()).save(any(DriverAssignment.class));
    }

    @Test
    void detachingADeletedDriver_keepsTheSpellsAndTheRecordedName() {
        DriverAssignment spell = new DriverAssignment();
        spell.setVehicle(vehicle);
        spell.setDriver(driver(5L, "Rahim Uddin"));
        spell.setDriverName("Rahim Uddin");
        when(assignmentRepository.findByDriverId(5L)).thenReturn(List.of(spell));

        assignmentService.detachDriver(5L);

        assertNull(spell.getDriver(), "the reference goes");
        assertEquals("Rahim Uddin", spell.getDriverName(), "the recorded name stays");
        verify(assignmentRepository).saveAll(List.of(spell));
        // Flushed before the driver row goes, so the foreign key is already clear.
        verify(assignmentRepository).flush();
    }

    @Test
    void detachingADriverWithNoHistory_touchesNothing() {
        when(assignmentRepository.findByDriverId(5L)).thenReturn(List.of());

        assignmentService.detachDriver(5L);

        verify(assignmentRepository, never()).saveAll(any());
        verify(assignmentRepository, never()).flush();
    }

    @Test
    void getAssignments_unknownSortField_isRejectedWithTheAllowedNames() {
        AssignmentFilter noFilter = new AssignmentFilter(null, null, null, null, null, null);

        IllegalArgumentException thrown = assertThrows(IllegalArgumentException.class,
                () -> assignmentService.getAssignments(0, 10, "password", "asc", noFilter));
        assertTrue(thrown.getMessage().contains("assignedAt"), thrown.getMessage());
    }

    @Test
    void getAssignments_sizeOverTheCap_isRejected() {
        AssignmentFilter noFilter = new AssignmentFilter(null, null, null, null, null, null);

        assertThrows(IllegalArgumentException.class,
                () -> assignmentService.getAssignments(0, 500, null, null, noFilter));
    }
}
