package com.example.stark_group_vms.service;

import com.example.stark_group_vms.config.PhotoProperties;
import com.example.stark_group_vms.dto.PhotoDownload;
import com.example.stark_group_vms.dto.PhotoResponse;
import com.example.stark_group_vms.entity.Driver;
import com.example.stark_group_vms.entity.DriverPhoto;
import com.example.stark_group_vms.entity.Vehicle;
import com.example.stark_group_vms.entity.VehiclePhoto;
import com.example.stark_group_vms.exception.ResourceNotFoundException;
import com.example.stark_group_vms.repository.DriverPhotoRepository;
import com.example.stark_group_vms.repository.DriverRepository;
import com.example.stark_group_vms.repository.VehiclePhotoRepository;
import com.example.stark_group_vms.repository.VehicleRepository;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.web.multipart.MultipartFile;

import java.io.IOException;
import java.time.LocalDateTime;
import java.time.temporal.ChronoUnit;
import java.util.List;

/**
 * Photos for vehicles and drivers. Both kinds live here rather than in two
 * services, because the only thing a photo endpoint does beyond storing bytes is
 * validate the upload, and that rule must be the same for both - a second copy
 * of it is a second thing to change and get wrong.
 *
 * <p>A vehicle or driver has at most one photo. Uploading again replaces it,
 * which is why the endpoint is a {@code PUT}: there is no collection to add to,
 * only one picture that is either there or not.
 */
@Service
public class PhotoService {

    private final VehicleRepository vehicleRepository;
    private final VehiclePhotoRepository vehiclePhotoRepository;
    private final DriverRepository driverRepository;
    private final DriverPhotoRepository driverPhotoRepository;
    private final PhotoProperties photoProperties;

    public PhotoService(VehicleRepository vehicleRepository,
                        VehiclePhotoRepository vehiclePhotoRepository,
                        DriverRepository driverRepository,
                        DriverPhotoRepository driverPhotoRepository,
                        PhotoProperties photoProperties) {
        this.vehicleRepository = vehicleRepository;
        this.vehiclePhotoRepository = vehiclePhotoRepository;
        this.driverRepository = driverRepository;
        this.driverPhotoRepository = driverPhotoRepository;
        this.photoProperties = photoProperties;
    }

    // --- Vehicles -----------------------------------------------------------

    @Transactional
    public PhotoResponse saveVehiclePhoto(Long vehicleId, MultipartFile upload) {
        Vehicle vehicle = requireVehicle(vehicleId);
        validate(upload);

        // Looked up rather than always inserted: the row shares the vehicle's id, so
        // a second upload has to overwrite the existing one instead of colliding
        // with it.
        VehiclePhoto photo = vehiclePhotoRepository.findById(vehicleId)
                .orElseGet(VehiclePhoto::new);
        photo.setVehicle(vehicle);
        photo.setContentType(upload.getContentType());
        photo.setContent(readBytes(upload));
        vehiclePhotoRepository.save(photo);

        vehicle.setPhotoUpdatedAt(stampNow());
        Vehicle saved = vehicleRepository.save(vehicle);
        return new PhotoResponse(saved.getId(), photo.getContentType(),
                photo.getContent().length, saved.getPhotoUpdatedAt());
    }

    @Transactional(readOnly = true)
    public PhotoDownload getVehiclePhoto(Long vehicleId) {
        requireVehicle(vehicleId);
        VehiclePhoto photo = vehiclePhotoRepository.findById(vehicleId)
                .orElseThrow(() -> new ResourceNotFoundException(
                        "Vehicle " + vehicleId + " has no photo"));
        return new PhotoDownload(photo.getContentType(), photo.getContent());
    }

    @Transactional
    public void deleteVehiclePhoto(Long vehicleId) {
        Vehicle vehicle = requireVehicle(vehicleId);
        if (vehicle.getPhotoUpdatedAt() == null) {
            throw new ResourceNotFoundException("Vehicle " + vehicleId + " has no photo");
        }
        vehiclePhotoRepository.deleteById(vehicleId);
        vehicle.setPhotoUpdatedAt(null);
        vehicleRepository.save(vehicle);
    }

    /**
     * Clears the photo of a vehicle being deleted. Silent when there is none, so
     * the caller does not have to ask first; the photo row points at the vehicle,
     * so without this the foreign key would refuse the delete.
     */
    @Transactional
    public void deleteVehiclePhotoIfPresent(Long vehicleId) {
        vehiclePhotoRepository.deleteById(vehicleId);
    }

    // --- Drivers ------------------------------------------------------------

    @Transactional
    public PhotoResponse saveDriverPhoto(Long driverId, MultipartFile upload) {
        Driver driver = requireDriver(driverId);
        validate(upload);

        DriverPhoto photo = driverPhotoRepository.findById(driverId)
                .orElseGet(DriverPhoto::new);
        photo.setDriver(driver);
        photo.setContentType(upload.getContentType());
        photo.setContent(readBytes(upload));
        driverPhotoRepository.save(photo);

        driver.setPhotoUpdatedAt(stampNow());
        Driver saved = driverRepository.save(driver);
        return new PhotoResponse(saved.getId(), photo.getContentType(),
                photo.getContent().length, saved.getPhotoUpdatedAt());
    }

    @Transactional(readOnly = true)
    public PhotoDownload getDriverPhoto(Long driverId) {
        requireDriver(driverId);
        DriverPhoto photo = driverPhotoRepository.findById(driverId)
                .orElseThrow(() -> new ResourceNotFoundException(
                        "Driver " + driverId + " has no photo"));
        return new PhotoDownload(photo.getContentType(), photo.getContent());
    }

    @Transactional
    public void deleteDriverPhoto(Long driverId) {
        Driver driver = requireDriver(driverId);
        if (driver.getPhotoUpdatedAt() == null) {
            throw new ResourceNotFoundException("Driver " + driverId + " has no photo");
        }
        driverPhotoRepository.deleteById(driverId);
        driver.setPhotoUpdatedAt(null);
        driverRepository.save(driver);
    }

    /** See {@link #deleteVehiclePhotoIfPresent(Long)}. */
    @Transactional
    public void deleteDriverPhotoIfPresent(Long driverId) {
        driverPhotoRepository.deleteById(driverId);
    }

    // --- Shared -------------------------------------------------------------

    /**
     * The one place an uploaded photo is judged, so a vehicle photo and a driver
     * photo can never come to accept different files.
     */
    /**
     * Truncated to microseconds, which is all a {@code timestamp(6)} column keeps.
     * Without this the value returned by the upload carries digits the database
     * drops, so it would never equal the stamp every later read reports - and a
     * client using it to bust its cache would be comparing two different values
     * for the same photo.
     */
    private LocalDateTime stampNow() {
        return LocalDateTime.now().truncatedTo(ChronoUnit.MICROS);
    }

    private void validate(MultipartFile upload) {
        if (upload == null || upload.isEmpty()) {
            throw new IllegalArgumentException("A photo file is required");
        }

        long maxBytes = photoProperties.getMaxFileSize().toBytes();
        if (upload.getSize() > maxBytes) {
            throw new IllegalArgumentException("Photo is larger than the "
                    + photoProperties.getMaxFileSize().toMegabytes() + " MB limit");
        }

        String contentType = upload.getContentType();
        List<String> allowed = photoProperties.getAllowedContentTypes();
        if (contentType == null || !allowed.contains(contentType.toLowerCase())) {
            throw new IllegalArgumentException("Unsupported photo type '" + contentType
                    + "'. Allowed values: " + String.join(", ", allowed));
        }
    }

    private byte[] readBytes(MultipartFile upload) {
        try {
            return upload.getBytes();
        } catch (IOException ex) {
            throw new IllegalStateException("Could not read the uploaded photo", ex);
        }
    }

    private Vehicle requireVehicle(Long vehicleId) {
        return vehicleRepository.findById(vehicleId)
                .orElseThrow(() -> new ResourceNotFoundException(
                        "Vehicle not found with id: " + vehicleId));
    }

    private Driver requireDriver(Long driverId) {
        return driverRepository.findById(driverId)
                .orElseThrow(() -> new ResourceNotFoundException(
                        "Driver not found with id: " + driverId));
    }
}
