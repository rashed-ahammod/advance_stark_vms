package com.example.stark_group_vms.service;

import com.example.stark_group_vms.dto.VehicleResponse;
import com.example.stark_group_vms.dto.VehicleStatusResponse;
import com.example.stark_group_vms.entity.Driver;
import com.example.stark_group_vms.entity.Vehicle;
import com.example.stark_group_vms.enums.DriverStatus;
import com.example.stark_group_vms.enums.VehicleStatus;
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

import java.util.stream.Collectors;

@Service
public class VehicleService {

    private final VehicleRepository vehicleRepository;
    private final DriverRepository driverRepository;

    public VehicleService(VehicleRepository vehicleRepository,
                          DriverRepository driverRepository) {
        this.vehicleRepository = vehicleRepository;
        this.driverRepository = driverRepository;
    }

    @Transactional(readOnly = true)
    public Page<VehicleResponse> getVehicles(int page, int size) {
        if (page < 0) {
            throw new IllegalArgumentException("Page index must not be less than zero");
        }
        if (size < 1) {
            throw new IllegalArgumentException("Page size must not be less than one");
        }
        Pageable pageable = PageRequest.of(page, size, Sort.by(Sort.Direction.DESC, "id"));
        return vehicleRepository.findAll(pageable).map(VehicleResponse::from);
    }

    @Transactional(readOnly = true)
    public VehicleResponse getVehicleById(Long id) {
        Vehicle vehicle = findEntityById(id);
        return VehicleResponse.from(vehicle);
    }

    @Transactional
    public VehicleResponse createVehicle(Vehicle vehicle) {
        String normalizedNumber = vehicle.getVehicleNumber().trim();
        if (vehicleRepository.existsByVehicleNumberIgnoreCase(normalizedNumber)) {
            throw new DuplicateResourceException("Vehicle with number '" + normalizedNumber + "' already exists");
        }
        vehicle.setId(null);
        vehicle.setVehicleNumber(normalizedNumber);
        // A driver is attached only through PUT /api/vehicles/{id}/driver/{driverId},
        // so that the assignment rules cannot be bypassed by the create body.
        vehicle.setDriver(null);
        if (vehicle.getStatus() == null) {
            vehicle.setStatus(VehicleStatus.AVAILABLE);
        }
        Vehicle saved = vehicleRepository.save(vehicle);
        return VehicleResponse.from(saved);
    }

    @Transactional
    public VehicleResponse updateVehicle(Long id, Vehicle updatedDetails) {
        Vehicle existing = findEntityById(id);

        String normalizedNumber = updatedDetails.getVehicleNumber().trim();
        if (vehicleRepository.existsByVehicleNumberIgnoreCaseAndIdNot(normalizedNumber, id)) {
            throw new DuplicateResourceException("Vehicle with number '" + normalizedNumber + "' already exists");
        }

        existing.setVehicleNumber(normalizedNumber);
        existing.setVehicleType(updatedDetails.getVehicleType());
        existing.setBrand(updatedDetails.getBrand());
        existing.setModel(updatedDetails.getModel());
        existing.setManufacturingYear(updatedDetails.getManufacturingYear());
        existing.setColor(updatedDetails.getColor());
        existing.setFuelType(updatedDetails.getFuelType());
        existing.setSeatingCapacity(updatedDetails.getSeatingCapacity());
        existing.setDriverName(updatedDetails.getDriverName());
        existing.setDriverPhone(updatedDetails.getDriverPhone());
        if (updatedDetails.getStatus() != null) {
            // A plain update is still a status change, so it obeys the same rules as
            // the dedicated endpoint rather than letting any state be written.
            applyStatus(existing, updatedDetails.getStatus());
        }
        // An update never changes the assignment; while a driver is assigned the
        // contact fields mirror that driver rather than whatever the body carried.
        syncDriverContact(existing);

        Vehicle saved = vehicleRepository.save(existing);
        return VehicleResponse.from(saved);
    }

    @Transactional(readOnly = true)
    public VehicleStatusResponse getStatus(Long vehicleId) {
        return VehicleStatusResponse.from(findEntityById(vehicleId));
    }

    @Transactional
    public VehicleResponse changeStatus(Long vehicleId, VehicleStatus status) {
        Vehicle vehicle = findEntityById(vehicleId);
        applyStatus(vehicle, status);

        Vehicle saved = vehicleRepository.save(vehicle);
        return VehicleResponse.from(saved);
    }

    @Transactional
    public VehicleResponse assignDriver(Long vehicleId, Long driverId) {
        Vehicle vehicle = findEntityById(vehicleId);
        Driver driver = driverRepository.findById(driverId)
                .orElseThrow(() -> new ResourceNotFoundException("Driver not found with id: " + driverId));

        if (driver.getStatus() != DriverStatus.ACTIVE) {
            throw new IllegalArgumentException("Driver '" + driver.getFullName() + "' is "
                    + driver.getStatus() + " and cannot be assigned to a vehicle");
        }

        // A driver drives one vehicle at a time. Re-assigning the same driver to the
        // vehicle they already hold is a no-op rather than a conflict.
        if (vehicleRepository.existsByDriverIdAndIdNot(driverId, vehicleId)) {
            String heldBy = vehicleRepository.findByDriverId(driverId)
                    .map(Vehicle::getVehicleNumber)
                    .orElse("another vehicle");
            throw new ResourceInUseException("Driver '" + driver.getFullName()
                    + "' is already assigned to vehicle '" + heldBy + "'");
        }

        vehicle.setDriver(driver);
        syncDriverContact(vehicle);

        Vehicle saved = vehicleRepository.save(vehicle);
        return VehicleResponse.from(saved);
    }

    @Transactional
    public VehicleResponse unassignDriver(Long vehicleId) {
        Vehicle vehicle = findEntityById(vehicleId);
        vehicle.setDriver(null);
        vehicle.setDriverName(null);
        vehicle.setDriverPhone(null);

        Vehicle saved = vehicleRepository.save(vehicle);
        return VehicleResponse.from(saved);
    }

    @Transactional
    public void deleteVehicle(Long id) {
        Vehicle existing = findEntityById(id);
        vehicleRepository.delete(existing);
    }

    /**
     * The single place a vehicle's status is written, so the transition matrix and
     * the IN_USE driver requirement hold no matter which endpoint was called.
     */
    private void applyStatus(Vehicle vehicle, VehicleStatus target) {
        VehicleStatus current = vehicle.getStatus();

        if (!current.canTransitionTo(target)) {
            String allowed = current.allowedTransitions().stream()
                    .map(String::valueOf)
                    .collect(Collectors.joining(", "));
            throw new IllegalArgumentException("Vehicle status cannot change from " + current
                    + " to " + target + ". Allowed from " + current + ": " + allowed);
        }

        if (target == VehicleStatus.IN_USE && vehicle.getDriver() == null) {
            throw new IllegalArgumentException(
                    "A vehicle cannot be set to IN_USE without an assigned driver");
        }

        vehicle.setStatus(target);
    }

    /**
     * Copies the assigned driver's name and phone onto the flat contact fields the
     * original API exposes, so both representations always agree. Left untouched
     * when no driver is assigned, where the fields are plain free text.
     */
    private void syncDriverContact(Vehicle vehicle) {
        Driver driver = vehicle.getDriver();
        if (driver != null) {
            vehicle.setDriverName(driver.getFullName());
            vehicle.setDriverPhone(driver.getPhone());
        }
    }

    private Vehicle findEntityById(Long id) {
        return vehicleRepository.findById(id)
                .orElseThrow(() -> new ResourceNotFoundException("Vehicle not found with id: " + id));
    }
}
