package com.example.stark_group_vms.service;

import com.example.stark_group_vms.dto.VehicleFilter;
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

import java.time.LocalDate;
import java.time.LocalDateTime;
import java.util.Optional;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertNull;
import static org.junit.jupiter.api.Assertions.assertThrows;
import static org.junit.jupiter.api.Assertions.assertTrue;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.never;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;

/**
 * Covers the status rules, which live entirely in the service and are therefore
 * invisible to the controller tests.
 */
class VehicleServiceTest {

    private VehicleRepository vehicleRepository;
    private DriverRepository driverRepository;
    private VehicleService vehicleService;
    private AssignmentService assignmentService;
    private PhotoService photoService;

    @BeforeEach
    void setUp() {
        vehicleRepository = mock(VehicleRepository.class);
        driverRepository = mock(DriverRepository.class);
        assignmentService = mock(AssignmentService.class);
        photoService = mock(PhotoService.class);
        vehicleService = new VehicleService(vehicleRepository, driverRepository,
                mock(VehicleDocumentService.class), mock(MaintenanceService.class),
                assignmentService, photoService);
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

    /** An assignable driver, whose licence date each test then sets for itself. */
    private Driver activeDriver(LocalDate licenceExpiry) {
        Driver driver = new Driver();
        driver.setId(5L);
        driver.setFullName("Rahim Uddin");
        driver.setPhone("+8801711000000");
        driver.setStatus(DriverStatus.ACTIVE);
        driver.setLicenceExpiryDate(licenceExpiry);
        when(driverRepository.findById(5L)).thenReturn(Optional.of(driver));
        return driver;
    }

    @Test
    void assignDriver_withALapsedLicence_isRefusedWithTheDate() {
        storedVehicle(VehicleStatus.AVAILABLE);
        activeDriver(LocalDate.now().minusDays(1));

        IllegalArgumentException thrown = assertThrows(IllegalArgumentException.class,
                () -> vehicleService.assignDriver(1L, 5L));
        assertTrue(thrown.getMessage().contains("licence that expired on "
                + LocalDate.now().minusDays(1)), thrown.getMessage());
    }

    /** Expiring soon is still valid, so it must not block the day's work. */
    @Test
    void assignDriver_withALicenceExpiringSoon_isAllowed() {
        storedVehicle(VehicleStatus.AVAILABLE);
        Driver driver = activeDriver(LocalDate.now().plusDays(3));

        VehicleResponse assigned = vehicleService.assignDriver(1L, 5L);

        assertEquals(driver.getId(), assigned.driverId());
    }

    /** A licence expiring today has not lapsed: the date is its last valid day. */
    @Test
    void assignDriver_withALicenceExpiringToday_isAllowed() {
        storedVehicle(VehicleStatus.AVAILABLE);
        activeDriver(LocalDate.now());

        assertEquals(5L, vehicleService.assignDriver(1L, 5L).driverId());
    }

    @Test
    void assignDriver_withNoRecordedLicenceExpiry_isAllowed() {
        storedVehicle(VehicleStatus.AVAILABLE);
        activeDriver(null);

        assertEquals(5L, vehicleService.assignDriver(1L, 5L).driverId());
    }

    private static final VehicleFilter NO_FILTER = new VehicleFilter(null, null, null, null, null, null);

    @Test
    void getVehicles_unknownSortField_isRejectedWithTheAllowedNames() {
        IllegalArgumentException thrown = assertThrows(IllegalArgumentException.class,
                () -> vehicleService.getVehicles(0, 10, "password", "asc", NO_FILTER));
        assertTrue(thrown.getMessage().startsWith("Cannot sort by 'password'. Allowed values: "),
                thrown.getMessage());
        assertTrue(thrown.getMessage().contains("vehicleNumber"), thrown.getMessage());
    }

    @Test
    void getVehicles_unknownSortDirection_isRejected() {
        IllegalArgumentException thrown = assertThrows(IllegalArgumentException.class,
                () -> vehicleService.getVehicles(0, 10, "id", "sideways", NO_FILTER));
        assertEquals("Invalid value 'sideways' for sortDir. Allowed values: asc, desc",
                thrown.getMessage());
    }

    @Test
    void getVehicles_pageSizeAboveTheCap_isRejected() {
        IllegalArgumentException thrown = assertThrows(IllegalArgumentException.class,
                () -> vehicleService.getVehicles(0, 101, null, null, NO_FILTER));
        assertEquals("Page size must not be greater than 100", thrown.getMessage());
    }

    @Test
    void getVehicles_negativePage_isRejected() {
        IllegalArgumentException thrown = assertThrows(IllegalArgumentException.class,
                () -> vehicleService.getVehicles(-1, 10, null, null, NO_FILTER));
        assertEquals("Page index must not be less than zero", thrown.getMessage());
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

    @Test
    void updateVehicle_withoutAnOdometer_keepsTheRecordedReading() {
        Vehicle stored = storedVehicle(VehicleStatus.AVAILABLE);
        stored.setCurrentOdometer(84500);
        Vehicle body = updateBodyWithoutStatus();
        assertNull(body.getCurrentOdometer(), "a new Vehicle must not default its odometer");

        VehicleResponse updated = vehicleService.updateVehicle(1L, body);

        assertEquals(84500, updated.currentOdometer(),
                "an update that says nothing about the odometer must not erase it");
    }

    @Test
    void updateVehicle_withAHigherOdometer_recordsIt() {
        Vehicle stored = storedVehicle(VehicleStatus.AVAILABLE);
        stored.setCurrentOdometer(84500);
        Vehicle body = updateBodyWithoutStatus();
        body.setCurrentOdometer(90000);

        assertEquals(90000, vehicleService.updateVehicle(1L, body).currentOdometer());
    }

    /**
     * A mistyped reading has to be correctable, so this endpoint accepts a lower
     * figure. Recording a service never lowers it; see MaintenanceServiceTest.
     */
    @Test
    void updateVehicle_withALowerOdometer_acceptsItAsACorrection() {
        Vehicle stored = storedVehicle(VehicleStatus.AVAILABLE);
        stored.setCurrentOdometer(850000);
        Vehicle body = updateBodyWithoutStatus();
        body.setCurrentOdometer(85000);

        assertEquals(85000, vehicleService.updateVehicle(1L, body).currentOdometer());
    }

    @Test
    void createVehicle_carriesTheOdometerThroughWhenGiven() {
        Vehicle body = new Vehicle();
        body.setVehicleNumber("DHA-METRO-GA-99-9999");
        body.setVehicleType(VehicleType.TRUCK);
        body.setBrand("Tata");
        body.setModel("LPT");
        body.setCurrentOdometer(12000);

        assertEquals(12000, vehicleService.createVehicle(body).currentOdometer());
    }

    @Test
    void createVehicle_withoutAnOdometer_leavesItUnknown() {
        Vehicle body = new Vehicle();
        body.setVehicleNumber("DHA-METRO-GA-88-8888");
        body.setVehicleType(VehicleType.CAR);
        body.setBrand("Toyota");
        body.setModel("Axio");

        assertNull(vehicleService.createVehicle(body).currentOdometer(),
                "an unknown odometer is null, not zero");
    }

    @Test
    void assignDriver_opensASpellInTheHistory() {
        storedVehicle(VehicleStatus.AVAILABLE);
        Driver driver = activeDriver(null);

        vehicleService.assignDriver(1L, 5L);

        verify(assignmentService).recordAssignment(any(Vehicle.class), eq(driver));
    }

    @Test
    void assignDriver_refused_writesNoHistory() {
        storedVehicle(VehicleStatus.AVAILABLE);
        activeDriver(LocalDate.now().minusDays(1));

        assertThrows(IllegalArgumentException.class, () -> vehicleService.assignDriver(1L, 5L));

        verify(assignmentService, never()).recordAssignment(any(), any());
    }

    @Test
    void unassignDriver_closesTheSpell() {
        storedVehicle(VehicleStatus.AVAILABLE);

        vehicleService.unassignDriver(1L);

        verify(assignmentService).recordRelease(1L);
    }

    @Test
    void deleteVehicle_takesItsAssignmentHistoryWithIt() {
        storedVehicle(VehicleStatus.AVAILABLE);

        vehicleService.deleteVehicle(1L);

        verify(assignmentService).deleteAllForVehicle(1L);
    }

    /** The photo row points at the vehicle, so it has to go with it. */
    @Test
    void deleteVehicle_takesItsPhotoWithIt() {
        storedVehicle(VehicleStatus.AVAILABLE);

        vehicleService.deleteVehicle(1L);

        verify(photoService).deleteVehiclePhotoIfPresent(1L);
    }

    /**
     * The entity is bound straight from the request body, so a client could put
     * this field in a create and claim a photo that was never uploaded - every
     * list would then show a broken image.
     */
    @Test
    void createVehicle_cannotClaimAPhotoThroughTheBody() {
        Vehicle body = new Vehicle();
        body.setVehicleNumber("DHA-METRO-GA-99-9999");
        body.setVehicleType(VehicleType.CAR);
        body.setBrand("Toyota");
        body.setModel("Corolla");
        body.setPhotoUpdatedAt(LocalDateTime.now());

        VehicleResponse created = vehicleService.createVehicle(body);

        assertFalse(created.hasPhoto());
        assertNull(created.photoUpdatedAt());
    }
}
