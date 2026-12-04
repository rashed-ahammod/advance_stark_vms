package com.example.stark_group_vms.service;

import com.example.stark_group_vms.dto.AssignmentFilter;
import com.example.stark_group_vms.dto.DriverAssignmentResponse;
import com.example.stark_group_vms.entity.Driver;
import com.example.stark_group_vms.entity.DriverAssignment;
import com.example.stark_group_vms.entity.Vehicle;
import com.example.stark_group_vms.repository.DriverAssignmentRepository;
import com.example.stark_group_vms.specification.AssignmentSpecifications;
import org.springframework.data.domain.Page;
import org.springframework.data.domain.PageRequest;
import org.springframework.data.domain.Pageable;
import org.springframework.data.domain.Sort;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.time.LocalDateTime;
import java.util.List;
import java.util.Map;
import java.util.Optional;
import java.util.Set;
import java.util.stream.Collectors;

/**
 * The record of who held which vehicle, and when. Rows are written only as a
 * consequence of assigning and releasing a driver - there is no endpoint that
 * creates, edits or deletes one - so the history says what actually happened.
 */
@Service
public class AssignmentService {

    public static final int MAX_PAGE_SIZE = 100;

    /** A history reads newest spell first. */
    public static final String DEFAULT_SORT_BY = "assignedAt";
    public static final String DEFAULT_SORT_DIR = "desc";

    public static final Set<String> SORTABLE_FIELDS = Set.of(
            "id", "assignedAt", "releasedAt", "driverName", "vehicleNumber");

    /** {@code vehicleNumber} lives on the vehicle, not on the row. */
    private static final Map<String, String> SORT_PATHS =
            Map.of("vehicleNumber", "vehicle.vehicleNumber");

    private final DriverAssignmentRepository assignmentRepository;

    public AssignmentService(DriverAssignmentRepository assignmentRepository) {
        this.assignmentRepository = assignmentRepository;
    }

    /**
     * Opens a spell for a driver taking a vehicle, closing whatever spell the
     * vehicle was in.
     *
     * <p>Re-assigning the driver who already holds the vehicle is a no-op at the
     * assignment endpoint, so it must be a no-op here too: it would otherwise cut
     * the spell in two and make a continuous stretch of driving look like a change
     * of hands.
     */
    @Transactional
    public void recordAssignment(Vehicle vehicle, Driver driver) {
        Optional<DriverAssignment> open =
                assignmentRepository.findByVehicleIdAndReleasedAtIsNull(vehicle.getId());

        if (open.isPresent()) {
            DriverAssignment current = open.get();
            if (current.getDriver() != null
                    && current.getDriver().getId().equals(driver.getId())) {
                return;
            }
            close(current);
        }

        DriverAssignment spell = new DriverAssignment();
        spell.setVehicle(vehicle);
        spell.setDriver(driver);
        spell.setDriverName(driver.getFullName());
        assignmentRepository.save(spell);
    }

    /** Closes the vehicle's open spell. Nothing to do if it has none. */
    @Transactional
    public void recordRelease(Long vehicleId) {
        assignmentRepository.findByVehicleIdAndReleasedAtIsNull(vehicleId)
                .ifPresent(this::close);
    }

    private void close(DriverAssignment spell) {
        spell.setReleasedAt(LocalDateTime.now());
        assignmentRepository.save(spell);
    }

    @Transactional(readOnly = true)
    public Page<DriverAssignmentResponse> getAssignments(int page, int size, String sortBy,
                                                         String sortDir,
                                                         AssignmentFilter filter) {
        if (page < 0) {
            throw new IllegalArgumentException("Page index must not be less than zero");
        }
        if (size < 1) {
            throw new IllegalArgumentException("Page size must not be less than one");
        }
        if (size > MAX_PAGE_SIZE) {
            throw new IllegalArgumentException(
                    "Page size must not be greater than " + MAX_PAGE_SIZE);
        }

        // Read once, so every open spell on the page is measured against the same moment.
        LocalDateTime now = LocalDateTime.now();
        Pageable pageable = PageRequest.of(page, size, resolveSort(sortBy, sortDir));
        return assignmentRepository
                .findAll(AssignmentSpecifications.matching(filter), pageable)
                .map(spell -> DriverAssignmentResponse.from(spell, now));
    }

    private Sort resolveSort(String sortBy, String sortDir) {
        if (sortBy == null || sortBy.isBlank()) {
            // Newest spell first; id breaks ties between two changes in one second.
            return Sort.by(Sort.Order.desc("assignedAt"), Sort.Order.desc("id"));
        }

        String field = sortBy.trim();
        if (!SORTABLE_FIELDS.contains(field)) {
            String allowed = SORTABLE_FIELDS.stream().sorted().collect(Collectors.joining(", "));
            throw new IllegalArgumentException(
                    "Cannot sort by '" + field + "'. Allowed values: " + allowed);
        }

        String direction = (sortDir == null || sortDir.isBlank())
                ? DEFAULT_SORT_DIR : sortDir.trim();
        if (!direction.equalsIgnoreCase("asc") && !direction.equalsIgnoreCase("desc")) {
            throw new IllegalArgumentException(
                    "Invalid value '" + sortDir + "' for sortDir. Allowed values: asc, desc");
        }

        // NULLS LAST in both directions: an open spell has no release date, and an
        // unknown value must never lead a sorted list.
        return Sort.by(new Sort.Order(Sort.Direction.fromString(direction),
                SORT_PATHS.getOrDefault(field, field)).nullsLast());
    }

    /** Clears everything belonging to a vehicle that is being deleted. */
    @Transactional
    public void deleteAllForVehicle(Long vehicleId) {
        assignmentRepository.deleteByVehicleId(vehicleId);
    }

    /**
     * Keeps a deleted driver's spells readable. The row holds the name recorded at
     * the time, so clearing the reference loses nothing a reader needs - whereas
     * deleting the rows would erase which vehicles the driver had held.
     */
    @Transactional
    public void detachDriver(Long driverId) {
        List<DriverAssignment> spells = assignmentRepository.findByDriverId(driverId);
        if (spells.isEmpty()) {
            return;
        }
        spells.forEach(spell -> spell.setDriver(null));
        assignmentRepository.saveAll(spells);
        // Flushed before the driver row goes, so the foreign key is already clear.
        assignmentRepository.flush();
    }
}
