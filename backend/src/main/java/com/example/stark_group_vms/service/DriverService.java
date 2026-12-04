package com.example.stark_group_vms.service;

import com.example.stark_group_vms.config.DocumentProperties;
import com.example.stark_group_vms.dto.DriverFilter;
import com.example.stark_group_vms.dto.DriverResponse;
import com.example.stark_group_vms.dto.VehicleResponse;
import com.example.stark_group_vms.entity.Driver;
import com.example.stark_group_vms.enums.DriverStatus;
import com.example.stark_group_vms.exception.DuplicateResourceException;
import com.example.stark_group_vms.exception.ResourceInUseException;
import com.example.stark_group_vms.exception.ResourceNotFoundException;
import com.example.stark_group_vms.repository.DriverRepository;
import com.example.stark_group_vms.repository.VehicleRepository;
import com.example.stark_group_vms.specification.DriverSpecifications;
import org.springframework.data.domain.Page;
import org.springframework.data.domain.PageRequest;
import org.springframework.data.domain.Pageable;
import org.springframework.data.domain.Sort;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.time.LocalDate;
import java.util.Optional;
import java.util.Set;
import java.util.stream.Collectors;

@Service
public class DriverService {

    private final DriverRepository driverRepository;
    private final VehicleRepository vehicleRepository;
    private final DocumentProperties documentProperties;
    private final AssignmentService assignmentService;
    private final PhotoService photoService;

    public DriverService(DriverRepository driverRepository,
                         VehicleRepository vehicleRepository,
                         DocumentProperties documentProperties,
                         AssignmentService assignmentService,
                         PhotoService photoService) {
        this.driverRepository = driverRepository;
        this.vehicleRepository = vehicleRepository;
        this.documentProperties = documentProperties;
        this.assignmentService = assignmentService;
        this.photoService = photoService;
    }

    /**
     * A licence lapses exactly as a vehicle document does, so it reuses that warning
     * window instead of introducing a second notion of "expiring soon" that could be
     * configured to disagree with the first.
     */
    private int warningDays() {
        return documentProperties.getExpiryWarningDays();
    }

    public static final int MAX_PAGE_SIZE = 100;

    public static final String DEFAULT_SORT_BY = "id";
    public static final String DEFAULT_SORT_DIR = "desc";

    /** The fields a client may sort by. See {@code VehicleService.SORTABLE_FIELDS}. */
    public static final Set<String> SORTABLE_FIELDS = Set.of(
            "id", "fullName", "phone", "licenceNumber", "licenceExpiryDate", "nationalId",
            "dateOfBirth", "email", "joiningDate", "status", "createdAt", "updatedAt");

    @Transactional(readOnly = true)
    public Page<DriverResponse> getDrivers(int page, int size, String sortBy, String sortDir,
                                           DriverFilter filter) {
        Pageable pageable = resolvePageable(page, size, sortBy, sortDir);
        // Read once, so every driver on the page is judged against the same date.
        LocalDate today = LocalDate.now();
        return driverRepository
                .findAll(DriverSpecifications.matching(filter, today, warningDays()), pageable)
                .map(driver -> DriverResponse.from(driver, today, warningDays()));
    }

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
    public DriverResponse getDriverById(Long id) {
        Driver driver = findEntityById(id);
        return toResponse(driver);
    }

    /**
     * The vehicle this driver holds, if any. Empty is a normal answer, not an error:
     * most drivers are between vehicles at any moment, and the caller needs to tell
     * that apart from asking about a driver who does not exist.
     */
    @Transactional(readOnly = true)
    public Optional<VehicleResponse> getAssignedVehicle(Long driverId) {
        findEntityById(driverId);
        return vehicleRepository.findByDriverId(driverId).map(VehicleResponse::from);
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
        // A photo exists only because one was uploaded; see VehicleService.createVehicle.
        driver.setPhotoUpdatedAt(null);
        if (driver.getStatus() == null) {
            driver.setStatus(DriverStatus.ACTIVE);
        }
        Driver saved = driverRepository.save(driver);
        return toResponse(saved);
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
        return toResponse(saved);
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
        // The driver's spells in the history stay, with the reference cleared and
        // the recorded name kept, so which vehicles they held is not erased.
        assignmentService.detachDriver(id);
        photoService.deleteDriverPhotoIfPresent(id);
        driverRepository.delete(existing);
    }

    private DriverResponse toResponse(Driver driver) {
        return DriverResponse.from(driver, LocalDate.now(), warningDays());
    }

    private Driver findEntityById(Long id) {
        return driverRepository.findById(id)
                .orElseThrow(() -> new ResourceNotFoundException("Driver not found with id: " + id));
    }
}
