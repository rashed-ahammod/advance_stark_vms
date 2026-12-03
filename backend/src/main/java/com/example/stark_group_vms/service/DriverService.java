package com.example.stark_group_vms.service;

import com.example.stark_group_vms.dto.DriverResponse;
import com.example.stark_group_vms.entity.Driver;
import com.example.stark_group_vms.enums.DriverStatus;
import com.example.stark_group_vms.exception.DuplicateResourceException;
import com.example.stark_group_vms.exception.ResourceInUseException;
import com.example.stark_group_vms.exception.ResourceNotFoundException;
import com.example.stark_group_vms.repository.DriverRepository;
import com.example.stark_group_vms.repository.VehicleRepository;
import org.springframework.data.domain.Page;
import org.springframework.data.domain.PageRequest;
import org.springframework.data.domain.Pageable;
import org.springframework.data.domain.Sort;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

@Service
public class DriverService {

    private final DriverRepository driverRepository;
    private final VehicleRepository vehicleRepository;

    public DriverService(DriverRepository driverRepository,
                         VehicleRepository vehicleRepository) {
        this.driverRepository = driverRepository;
        this.vehicleRepository = vehicleRepository;
    }

    @Transactional(readOnly = true)
    public Page<DriverResponse> getDrivers(int page, int size) {
        if (page < 0) {
            throw new IllegalArgumentException("Page index must not be less than zero");
        }
        if (size < 1) {
            throw new IllegalArgumentException("Page size must not be less than one");
        }
        Pageable pageable = PageRequest.of(page, size, Sort.by(Sort.Direction.DESC, "id"));
        return driverRepository.findAll(pageable).map(DriverResponse::from);
    }

    @Transactional(readOnly = true)
    public DriverResponse getDriverById(Long id) {
        Driver driver = findEntityById(id);
        return DriverResponse.from(driver);
    }

    @Transactional
    public DriverResponse createDriver(Driver driver) {
        String normalizedPhone = driver.getPhone().trim();
        String normalizedLicence = driver.getLicenceNumber().trim();

        if (driverRepository.existsByPhoneIgnoreCase(normalizedPhone)) {
            throw new DuplicateResourceException("Driver with phone '" + normalizedPhone + "' already exists");
        }
        if (driverRepository.existsByLicenceNumberIgnoreCase(normalizedLicence)) {
            throw new DuplicateResourceException("Driver with licence number '" + normalizedLicence + "' already exists");
        }

        driver.setId(null);
        driver.setPhone(normalizedPhone);
        driver.setLicenceNumber(normalizedLicence);
        if (driver.getStatus() == null) {
            driver.setStatus(DriverStatus.ACTIVE);
        }
        Driver saved = driverRepository.save(driver);
        return DriverResponse.from(saved);
    }

    @Transactional
    public DriverResponse updateDriver(Long id, Driver updatedDetails) {
        Driver existing = findEntityById(id);

        String normalizedPhone = updatedDetails.getPhone().trim();
        String normalizedLicence = updatedDetails.getLicenceNumber().trim();

        if (driverRepository.existsByPhoneIgnoreCaseAndIdNot(normalizedPhone, id)) {
            throw new DuplicateResourceException("Driver with phone '" + normalizedPhone + "' already exists");
        }
        if (driverRepository.existsByLicenceNumberIgnoreCaseAndIdNot(normalizedLicence, id)) {
            throw new DuplicateResourceException("Driver with licence number '" + normalizedLicence + "' already exists");
        }

        existing.setFullName(updatedDetails.getFullName());
        existing.setPhone(normalizedPhone);
        existing.setLicenceNumber(normalizedLicence);
        existing.setLicenceExpiryDate(updatedDetails.getLicenceExpiryDate());
        existing.setNationalId(updatedDetails.getNationalId());
        existing.setDateOfBirth(updatedDetails.getDateOfBirth());
        existing.setEmail(updatedDetails.getEmail());
        existing.setAddress(updatedDetails.getAddress());
        existing.setJoiningDate(updatedDetails.getJoiningDate());
        if (updatedDetails.getStatus() != null) {
            existing.setStatus(updatedDetails.getStatus());
        }

        Driver saved = driverRepository.save(existing);
        return DriverResponse.from(saved);
    }

    @Transactional
    public void deleteDriver(Long id) {
        Driver existing = findEntityById(id);
        // Deleting an assigned driver would leave the vehicle pointing at nobody,
        // so the assignment has to be released deliberately first.
        if (vehicleRepository.existsByDriverId(id)) {
            String heldBy = vehicleRepository.findByDriverId(id)
                    .map(vehicle -> vehicle.getVehicleNumber())
                    .orElse("a vehicle");
            throw new ResourceInUseException("Driver '" + existing.getFullName()
                    + "' is assigned to vehicle '" + heldBy + "' and cannot be deleted");
        }
        driverRepository.delete(existing);
    }

    private Driver findEntityById(Long id) {
        return driverRepository.findById(id)
                .orElseThrow(() -> new ResourceNotFoundException("Driver not found with id: " + id));
    }
}
