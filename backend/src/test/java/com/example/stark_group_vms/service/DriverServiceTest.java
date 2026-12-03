package com.example.stark_group_vms.service;

import com.example.stark_group_vms.dto.DriverResponse;
import com.example.stark_group_vms.entity.Driver;
import com.example.stark_group_vms.enums.DriverStatus;
import com.example.stark_group_vms.repository.DriverRepository;
import com.example.stark_group_vms.repository.VehicleRepository;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;

import java.util.Optional;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertNull;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.when;

class DriverServiceTest {

    private DriverRepository driverRepository;
    private DriverService driverService;

    @BeforeEach
    void setUp() {
        driverRepository = mock(DriverRepository.class);
        driverService = new DriverService(driverRepository, mock(VehicleRepository.class));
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
}
