package com.example.stark_group_vms.service;

import com.example.stark_group_vms.dto.VehicleResponse;
import com.example.stark_group_vms.entity.Driver;
import com.example.stark_group_vms.entity.Vehicle;
import com.example.stark_group_vms.enums.DriverStatus;
import com.example.stark_group_vms.enums.VehicleStatus;
import com.example.stark_group_vms.enums.VehicleType;
import com.example.stark_group_vms.repository.DriverRepository;
import com.example.stark_group_vms.repository.VehicleRepository;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;

import java.util.Optional;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertNull;
import static org.junit.jupiter.api.Assertions.assertThrows;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.when;

/**
 * Covers the status rules, which live entirely in the service and are therefore
 * invisible to the controller tests.
 */
class VehicleServiceTest {

    private VehicleRepository vehicleRepository;
    private DriverRepository driverRepository;
    private VehicleService vehicleService;

    @BeforeEach
    void setUp() {
        vehicleRepository = mock(VehicleRepository.class);
        driverRepository = mock(DriverRepository.class);
        vehicleService = new VehicleService(vehicleRepository, driverRepository);
        when(vehicleRepository.save(any(Vehicle.class)))
                .thenAnswer(invocation -> invocation.getArgument(0));
    }

    private Vehicle storedVehicle(VehicleStatus status) {
        Vehicle vehicle = new Vehicle();
        vehicle.setId(1L);
        vehicle.setVehicleNumber("DHA-METRO-GA-12-3456");
        vehicle.setVehicleType(VehicleType.CAR);
        vehicle.setBrand("Toyota");
        vehicle.setModel("Corolla");
        vehicle.setStatus(status);
        when(vehicleRepository.findById(1L)).thenReturn(Optional.of(vehicle));
        return vehicle;
    }

    /** A request body carrying no status must leave the stored one alone. */
    private Vehicle updateBodyWithoutStatus() {
        Vehicle body = new Vehicle();
        body.setVehicleNumber("DHA-METRO-GA-12-3456");
        body.setVehicleType(VehicleType.CAR);
        body.setBrand("Toyota");
        body.setModel("Corolla");
        assertNull(body.getStatus(), "a new Vehicle must not default its status");
        return body;
    }

    @Test
    void createVehicle_withoutStatus_defaultsToAvailable() {
        Vehicle body = updateBodyWithoutStatus();

        VehicleResponse created = vehicleService.createVehicle(body);

        assertEquals(VehicleStatus.AVAILABLE, created.status());
    }

    @Test
    void updateVehicle_withoutStatus_keepsStoredStatus() {
        storedVehicle(VehicleStatus.MAINTENANCE);

        VehicleResponse updated = vehicleService.updateVehicle(1L, updateBodyWithoutStatus());

        assertEquals(VehicleStatus.MAINTENANCE, updated.status());
    }

    @Test
    void updateVehicle_forbiddenStatus_isRejectedLikeTheStatusEndpoint() {
        storedVehicle(VehicleStatus.INACTIVE);
        Vehicle body = updateBodyWithoutStatus();
        body.setStatus(VehicleStatus.IN_USE);

        IllegalArgumentException thrown = assertThrows(IllegalArgumentException.class,
                () -> vehicleService.updateVehicle(1L, body));
        assertEquals("Vehicle status cannot change from INACTIVE to IN_USE. "
                + "Allowed from INACTIVE: AVAILABLE, MAINTENANCE", thrown.getMessage());
    }

    @Test
    void changeStatus_inUseWithoutDriver_isRejected() {
        storedVehicle(VehicleStatus.AVAILABLE);

        IllegalArgumentException thrown = assertThrows(IllegalArgumentException.class,
                () -> vehicleService.changeStatus(1L, VehicleStatus.IN_USE));
        assertEquals("A vehicle cannot be set to IN_USE without an assigned driver",
                thrown.getMessage());
    }

    @Test
    void changeStatus_inUseWithDriver_isAccepted() {
        Vehicle vehicle = storedVehicle(VehicleStatus.AVAILABLE);
        Driver driver = new Driver();
        driver.setId(7L);
        driver.setFullName("Rahim Uddin");
        driver.setPhone("+8801711000000");
        driver.setStatus(DriverStatus.ACTIVE);
        vehicle.setDriver(driver);

        VehicleResponse updated = vehicleService.changeStatus(1L, VehicleStatus.IN_USE);

        assertEquals(VehicleStatus.IN_USE, updated.status());
    }

    @Test
    void changeStatus_sameStatus_isANoOp() {
        storedVehicle(VehicleStatus.MAINTENANCE);

        VehicleResponse updated = vehicleService.changeStatus(1L, VehicleStatus.MAINTENANCE);

        assertEquals(VehicleStatus.MAINTENANCE, updated.status());
    }
}
