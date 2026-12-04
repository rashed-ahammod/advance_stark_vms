package com.example.stark_group_vms.service;

import com.example.stark_group_vms.dto.VehicleFilter;
import com.example.stark_group_vms.dto.VehicleResponse;
import com.example.stark_group_vms.dto.VehicleStatusResponse;
import com.example.stark_group_vms.entity.Driver;
import com.example.stark_group_vms.entity.Vehicle;
import com.example.stark_group_vms.enums.DocumentExpiryStatus;
import com.example.stark_group_vms.enums.DriverStatus;
import com.example.stark_group_vms.enums.VehicleStatus;
import com.example.stark_group_vms.exception.DuplicateResourceException;
import com.example.stark_group_vms.exception.ResourceInUseException;
import com.example.stark_group_vms.exception.ResourceNotFoundException;
import com.example.stark_group_vms.repository.DriverRepository;
import com.example.stark_group_vms.repository.VehicleRepository;
import com.example.stark_group_vms.specification.VehicleSpecifications;
import org.springframework.data.domain.Page;
import org.springframework.data.domain.PageRequest;
import org.springframework.data.domain.Pageable;
import org.springframework.data.domain.Sort;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.time.LocalDate;
import java.util.Set;
import java.util.stream.Collectors;

@Service
public class VehicleService {

    private final VehicleRepository vehicleRepository;
    private final DriverRepository driverRepository;
    private final VehicleDocumentService vehicleDocumentService;
    private final MaintenanceService maintenanceService;
    private final AssignmentService assignmentService;
    private final PhotoService photoService;

    public VehicleService(VehicleRepository vehicleRepository,
                          DriverRepository driverRepository,
                          VehicleDocumentService vehicleDocumentService,
                          MaintenanceService maintenanceService,
                          AssignmentService assignmentService,
                          PhotoService photoService) {
        this.vehicleRepository = vehicleRepository;
        this.driverRepository = driverRepository;
        this.vehicleDocumentService = vehicleDocumentService;
        this.maintenanceService = maintenanceService;
        this.assignmentService = assignmentService;
        this.photoService = photoService;
    }

    public static final int MAX_PAGE_SIZE = 100;

    public static final String DEFAULT_SORT_BY = "id";
    public static final String DEFAULT_SORT_DIR = "desc";

    /**
     * Public so {@code GET /api/meta} can report exactly what is enforced here. A
     * client reading it is reading the rule, not a copy of it.
     */
    public static final Set<String> SORTABLE_FIELDS = Set.of(
            "id", "vehicleNumber", "vehicleType", "brand", "model", "manufacturingYear",
            "fuelType", "seatingCapacity", "currentOdometer", "driverName", "status",
            "createdAt", "updatedAt");

    @Transactional(readOnly = true)
    public Page<VehicleResponse> getVehicles(int page, int size, String sortBy, String sortDir,
                                             VehicleFilter filter) {
        Pageable pageable = resolvePageable(page, size, sortBy, sortDir);
        return vehicleRepository.findAll(VehicleSpecifications.matching(filter), pageable)
                .map(VehicleResponse::from);
    }

    /**
     * Validates paging and sorting together, so an unknown sort field is a 400 with
     * the allowed names rather than a 500 from deep inside Spring Data.
     */
    private Pageable resolvePageable(int page, int size, String sortBy, String sortDir) {
        if (page < 0) {
            throw new IllegalArgumentException("Page index must not be less than zero");
        }
        if (size < 1) {
            throw new IllegalArgumentException("Page size must not be less than one");
        }
        // An unbounded size lets one request pull the whole table; the cap keeps a
        // single page cheap and is high enough for any list a client renders.
        if (size > MAX_PAGE_SIZE) {
            throw new IllegalArgumentException(
                    "Page size must not be greater than " + MAX_PAGE_SIZE);
        }
        return PageRequest.of(page, size, resolveSort(sortBy, sortDir));
    }

    private Sort resolveSort(String sortBy, String sortDir) {
        String field = (sortBy == null || sortBy.isBlank()) ? DEFAULT_SORT_BY : sortBy.trim();
        if (!SORTABLE_FIELDS.contains(field)) {
            String allowed = SORTABLE_FIELDS.stream().sorted().collect(Collectors.joining(", "));
            throw new IllegalArgumentException(
                    "Cannot sort by '" + field + "'. Allowed values: " + allowed);
        }

        String direction =
                (sortDir == null || sortDir.isBlank()) ? DEFAULT_SORT_DIR : sortDir.trim();
        if (!direction.equalsIgnoreCase("asc") && !direction.equalsIgnoreCase("desc")) {
            throw new IllegalArgumentException(
                    "Invalid value '" + sortDir + "' for sortDir. Allowed values: asc, desc");
        }

        // NULLS LAST in both directions: an unknown value must never lead a sorted
        // list. PostgreSQL would otherwise put nulls first on a descending sort.
        return Sort.by(new Sort.Order(Sort.Direction.fromString(direction), field).nullsLast());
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
        // Likewise: a photo exists only because one was uploaded, so a create body
        // cannot claim one by carrying this field.
        vehicle.setPhotoUpdatedAt(null);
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
        // Kept when the body carries no reading, for the same reason as status: a
        // client that does not know about the field must not be able to erase a
        // recorded odometer by leaving it out of an otherwise ordinary update.
        //
        // A lower reading sent deliberately is accepted, because a mistyped reading
        // has to be correctable. Only this endpoint can lower it; recording a
        // service never does.
        if (updatedDetails.getCurrentOdometer() != null) {
            existing.setCurrentOdometer(updatedDetails.getCurrentOdometer());
        }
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

        // A lapsed licence is the one thing a fleet manager must not be able to do
        // by accident, so it is refused here rather than only reported on a screen.
        // A licence expiring soon is still valid and is allowed through.
        if (DocumentExpiryStatus.isExpired(driver.getLicenceExpiryDate(), LocalDate.now())) {
            throw new IllegalArgumentException("Driver '" + driver.getFullName()
                    + "' has a licence that expired on " + driver.getLicenceExpiryDate()
                    + " and cannot be assigned to a vehicle");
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
        // Opens a spell in the history, and closes whichever one the vehicle was in.
        assignmentService.recordAssignment(saved, driver);
        return VehicleResponse.from(saved);
    }

    @Transactional
    public VehicleResponse unassignDriver(Long vehicleId) {
        Vehicle vehicle = findEntityById(vehicleId);
        vehicle.setDriver(null);
        vehicle.setDriverName(null);
        vehicle.setDriverPhone(null);

        Vehicle saved = vehicleRepository.save(vehicle);
        assignmentService.recordRelease(vehicleId);
        return VehicleResponse.from(saved);
    }

    @Transactional
    public void deleteVehicle(Long id) {
        Vehicle existing = findEntityById(id);
        // The documents and the maintenance history reference this vehicle, so they
        // go first; otherwise the foreign key refuses the delete and the caller
        // sees a bare conflict.
        vehicleDocumentService.deleteAllForVehicle(id);
        maintenanceService.deleteAllForVehicle(id);
        assignmentService.deleteAllForVehicle(id);
        photoService.deleteVehiclePhotoIfPresent(id);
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
