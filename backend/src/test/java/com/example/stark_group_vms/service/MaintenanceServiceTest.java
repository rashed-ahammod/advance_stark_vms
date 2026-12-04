package com.example.stark_group_vms.service;

import com.example.stark_group_vms.entity.MaintenanceRecord;
import com.example.stark_group_vms.entity.Vehicle;
import com.example.stark_group_vms.enums.MaintenanceType;
import com.example.stark_group_vms.enums.VehicleStatus;
import com.example.stark_group_vms.repository.MaintenanceRecordRepository;
import com.example.stark_group_vms.repository.VehicleRepository;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;

import java.time.LocalDate;
import java.util.List;
import java.util.Optional;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertNull;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.never;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;

/**
 * How a service reading moves the vehicle's odometer. The rule that matters is
 * that it only ever moves forward: workshop slips are typed in out of order, and
 * treating the latest entry as the current reading would rewind the vehicle.
 */
class MaintenanceServiceTest {

    private MaintenanceRecordRepository maintenanceRepository;
    private VehicleRepository vehicleRepository;
    private MaintenanceService maintenanceService;
    private Vehicle vehicle;

    @BeforeEach
    void setUp() {
        maintenanceRepository = mock(MaintenanceRecordRepository.class);
        vehicleRepository = mock(VehicleRepository.class);
        maintenanceService = new MaintenanceService(maintenanceRepository, vehicleRepository);

        vehicle = new Vehicle();
        vehicle.setId(1L);
        vehicle.setVehicleNumber("DHA-METRO-GA-12-3456");
        vehicle.setStatus(VehicleStatus.AVAILABLE);
        when(vehicleRepository.findById(1L)).thenReturn(Optional.of(vehicle));
        when(maintenanceRepository.save(any(MaintenanceRecord.class)))
                .thenAnswer(invocation -> invocation.getArgument(0));
    }

    private MaintenanceRecord body(Integer odometerReading) {
        MaintenanceRecord record = new MaintenanceRecord();
        record.setServiceDate(LocalDate.now().minusDays(1));
        record.setMaintenanceType(MaintenanceType.OIL_CHANGE);
        record.setOdometerReading(odometerReading);
        return record;
    }

    @Test
    void recordingAService_setsTheOdometerOnAVehicleThatHadNone() {
        assertNull(vehicle.getCurrentOdometer());

        maintenanceService.createRecord(1L, body(84500));

        assertEquals(84500, vehicle.getCurrentOdometer());
        verify(vehicleRepository).save(vehicle);
    }

    @Test
    void aHigherReading_movesTheOdometerForward() {
        vehicle.setCurrentOdometer(84500);

        maintenanceService.createRecord(1L, body(91000));

        assertEquals(91000, vehicle.getCurrentOdometer());
    }

    /** A slip from three months ago, typed in today, must not rewind the vehicle. */
    @Test
    void aLowerReading_isRecordedOnTheServiceButLeavesTheVehicleAlone() {
        vehicle.setCurrentOdometer(91000);

        var saved = maintenanceService.createRecord(1L, body(84500));

        assertEquals(84500, saved.odometerReading(), "the service keeps its own reading");
        assertEquals(91000, vehicle.getCurrentOdometer(), "the vehicle must not go backwards");
        verify(vehicleRepository, never()).save(any(Vehicle.class));
    }

    @Test
    void aReadingEqualToTheCurrentOne_changesNothing() {
        vehicle.setCurrentOdometer(91000);

        maintenanceService.createRecord(1L, body(91000));

        assertEquals(91000, vehicle.getCurrentOdometer());
        verify(vehicleRepository, never()).save(any(Vehicle.class));
    }

    @Test
    void aServiceWithNoReading_leavesTheOdometerAlone() {
        vehicle.setCurrentOdometer(91000);

        maintenanceService.createRecord(1L, body(null));

        assertEquals(91000, vehicle.getCurrentOdometer());
        verify(vehicleRepository, never()).save(any(Vehicle.class));
    }

    @Test
    void aServiceWithNoReading_onAVehicleWithNone_leavesItUnknown() {
        maintenanceService.createRecord(1L, body(null));

        assertNull(vehicle.getCurrentOdometer(), "an unknown odometer stays null, not zero");
    }

    /** Correcting a service's reading upward moves the vehicle too. */
    @Test
    void correctingAServiceReadingUpward_movesTheOdometer() {
        vehicle.setCurrentOdometer(84500);
        MaintenanceRecord stored = new MaintenanceRecord();
        stored.setId(3L);
        stored.setVehicle(vehicle);
        stored.setServiceDate(LocalDate.now().minusDays(2));
        stored.setMaintenanceType(MaintenanceType.OIL_CHANGE);
        stored.setOdometerReading(84500);
        when(maintenanceRepository.findByIdAndVehicleId(3L, 1L)).thenReturn(Optional.of(stored));

        maintenanceService.updateRecord(1L, 3L, body(95000));

        assertEquals(95000, vehicle.getCurrentOdometer());
    }

    @Test
    void correctingAServiceReadingDownward_leavesTheVehicleAlone() {
        vehicle.setCurrentOdometer(95000);
        MaintenanceRecord stored = new MaintenanceRecord();
        stored.setId(3L);
        stored.setVehicle(vehicle);
        stored.setServiceDate(LocalDate.now().minusDays(2));
        stored.setMaintenanceType(MaintenanceType.OIL_CHANGE);
        stored.setOdometerReading(95000);
        when(maintenanceRepository.findByIdAndVehicleId(3L, 1L)).thenReturn(Optional.of(stored));

        maintenanceService.updateRecord(1L, 3L, body(80000));

        assertEquals(95000, vehicle.getCurrentOdometer(),
                "a corrected service reading cannot pull the vehicle backwards");
    }

    /**
     * Two records can share a vehicle's latest service date - the same slip typed
     * twice, or two jobs done the same day - and the query returns both. The feed
     * must not then show one vehicle twice with two different next-service dates,
     * so the later-entered record is the one that stands.
     */
    @Test
    void dueBy_keepsOneRecordPerVehicle() {
        LocalDate serviceDay = LocalDate.now().minusDays(10);
        MaintenanceRecord earlier = dueRecord(1L, vehicle, serviceDay, LocalDate.now());
        MaintenanceRecord later = dueRecord(2L, vehicle, serviceDay, LocalDate.now().plusDays(5));
        Vehicle other = new Vehicle();
        other.setId(2L);
        MaintenanceRecord otherVehicle = dueRecord(3L, other, serviceDay, LocalDate.now());
        when(maintenanceRepository.findDueByOnLatestRecord(any()))
                .thenReturn(List.of(earlier, later, otherVehicle));

        List<MaintenanceRecord> due = maintenanceService.dueBy(LocalDate.now().plusDays(30));

        assertEquals(List.of(2L, 3L), due.stream().map(MaintenanceRecord::getId).toList());
    }

    @Test
    void dueBy_asksTheDatabaseForTheWindowItWasGiven() {
        LocalDate until = LocalDate.now().plusDays(30);
        when(maintenanceRepository.findDueByOnLatestRecord(any())).thenReturn(List.of());

        maintenanceService.dueBy(until);

        verify(maintenanceRepository).findDueByOnLatestRecord(until);
    }

    private MaintenanceRecord dueRecord(long id, Vehicle owner, LocalDate serviceDate,
                                        LocalDate nextServiceDate) {
        MaintenanceRecord record = new MaintenanceRecord();
        record.setId(id);
        record.setVehicle(owner);
        record.setMaintenanceType(MaintenanceType.ROUTINE_SERVICE);
        record.setServiceDate(serviceDate);
        record.setNextServiceDate(nextServiceDate);
        return record;
    }
}
