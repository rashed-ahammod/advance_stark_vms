package com.example.stark_group_vms.service;

import com.example.stark_group_vms.config.DocumentProperties;
import com.example.stark_group_vms.dto.DriverResponse;
import com.example.stark_group_vms.entity.Driver;
import com.example.stark_group_vms.enums.DriverStatus;
import com.example.stark_group_vms.repository.DriverRepository;
import com.example.stark_group_vms.exception.ResourceNotFoundException;
import com.example.stark_group_vms.repository.VehicleRepository;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;

import java.time.LocalDate;
import java.time.LocalDateTime;
import java.util.Optional;

import com.example.stark_group_vms.enums.DocumentExpiryStatus;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertNull;
import static org.junit.jupiter.api.Assertions.assertThrows;
import static org.junit.jupiter.api.Assertions.assertTrue;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;

class DriverServiceTest {

    private DriverRepository driverRepository;
    private DriverService driverService;
    private AssignmentService assignmentService;
    private PhotoService photoService;

    @BeforeEach
    void setUp() {
        driverRepository = mock(DriverRepository.class);
        assignmentService = mock(AssignmentService.class);
        photoService = mock(PhotoService.class);
        driverService = new DriverService(driverRepository, mock(VehicleRepository.class),
                new DocumentProperties(), assignmentService, photoService);
        when(driverRepository.save(any(Driver.class)))
                .thenAnswer(invocation -> invocation.getArgument(0));
    }

    private Driver body() {
        Driver driver = new Driver();
        driver.setFullName("Rahim Uddin");
        driver.setPhone("+8801711000000");
        driver.setLicenceNumber("DK-2019-0098765");
        assertNull(driver.getStatus(), "a new Driver must not default its status");
        return driver;
    }

    @Test
    void createDriver_withoutStatus_defaultsToActive() {
        DriverResponse created = driverService.createDriver(body());

        assertEquals(DriverStatus.ACTIVE, created.status());
    }

    @Test
    void updateDriver_withoutStatus_keepsStoredStatus() {
        Driver stored = body();
        stored.setId(1L);
        stored.setStatus(DriverStatus.SUSPENDED);
        when(driverRepository.findById(1L)).thenReturn(Optional.of(stored));

        DriverResponse updated = driverService.updateDriver(1L, body());

        assertEquals(DriverStatus.SUSPENDED, updated.status());
    }

    @Test
    void createDriver_reportsTheLicenceAsExpiringWithinTheWarningWindow() {
        Driver body = body();
        body.setLicenceExpiryDate(LocalDate.now().plusDays(10));

        DriverResponse created = driverService.createDriver(body);

        assertEquals(DocumentExpiryStatus.EXPIRING_SOON, created.licenceExpiryStatus());
        assertEquals(10L, created.daysUntilLicenceExpiry());
    }

    @Test
    void createDriver_reportsALapsedLicenceAsExpiredWithNegativeDays() {
        Driver body = body();
        body.setLicenceExpiryDate(LocalDate.now().minusDays(4));

        DriverResponse created = driverService.createDriver(body);

        assertEquals(DocumentExpiryStatus.EXPIRED, created.licenceExpiryStatus());
        assertEquals(-4L, created.daysUntilLicenceExpiry());
    }

    /** No recorded date is NO_EXPIRY, not a zero countdown. */
    @Test
    void createDriver_withoutALicenceDate_reportsNoExpiry() {
        DriverResponse created = driverService.createDriver(body());

        assertEquals(DocumentExpiryStatus.NO_EXPIRY, created.licenceExpiryStatus());
        assertNull(created.daysUntilLicenceExpiry());
    }

    /** The configured window moves the boundary, and the response must follow it. */
    @Test
    void createDriver_withAShorterWindow_callsTheSameLicenceValid() {
        DocumentProperties sevenDays = new DocumentProperties();
        sevenDays.setExpiryWarningDays(7);
        DriverService service = new DriverService(driverRepository,
                mock(VehicleRepository.class), sevenDays, assignmentService,
                mock(PhotoService.class));
        Driver body = body();
        body.setLicenceExpiryDate(LocalDate.now().plusDays(10));

        assertEquals(DocumentExpiryStatus.VALID,
                service.createDriver(body).licenceExpiryStatus());
    }

    @Test
    void getAssignedVehicle_forADriverHoldingNone_isEmptyRatherThanAnError() {
        Driver driver = new Driver();
        driver.setId(3L);
        when(driverRepository.findById(3L)).thenReturn(Optional.of(driver));

        assertTrue(driverService.getAssignedVehicle(3L).isEmpty());
    }

    @Test
    void getAssignedVehicle_forAMissingDriver_isNotFound() {
        when(driverRepository.findById(99L)).thenReturn(Optional.empty());

        assertThrows(ResourceNotFoundException.class,
                () -> driverService.getAssignedVehicle(99L));
    }

    @Test
    void deleteDriver_keepsTheirSpellsByDetachingThem() {
        Driver existing = new Driver();
        existing.setId(5L);
        existing.setFullName("Rahim Uddin");
        when(driverRepository.findById(5L)).thenReturn(Optional.of(existing));

        driverService.deleteDriver(5L);

        verify(assignmentService).detachDriver(5L);
        verify(photoService).deleteDriverPhotoIfPresent(5L);
        verify(driverRepository).delete(existing);
    }

    /** See {@code VehicleServiceTest.createVehicle_cannotClaimAPhotoThroughTheBody}. */
    @Test
    void createDriver_cannotClaimAPhotoThroughTheBody() {
        Driver body = body();
        body.setPhotoUpdatedAt(LocalDateTime.now());

        DriverResponse created = driverService.createDriver(body);

        assertFalse(created.hasPhoto());
        assertNull(created.photoUpdatedAt());
    }
}
