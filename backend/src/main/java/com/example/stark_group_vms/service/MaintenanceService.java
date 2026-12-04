package com.example.stark_group_vms.service;

import com.example.stark_group_vms.dto.MaintenanceFilter;
import com.example.stark_group_vms.dto.MaintenanceRecordResponse;
import com.example.stark_group_vms.entity.MaintenanceRecord;
import com.example.stark_group_vms.entity.Vehicle;
import com.example.stark_group_vms.exception.ResourceNotFoundException;
import com.example.stark_group_vms.repository.MaintenanceRecordRepository;
import com.example.stark_group_vms.repository.VehicleRepository;
import com.example.stark_group_vms.specification.MaintenanceSpecifications;
import org.springframework.data.domain.Page;
import org.springframework.data.domain.PageRequest;
import org.springframework.data.domain.Pageable;
import org.springframework.data.domain.Sort;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.time.LocalDate;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.Set;
import java.util.stream.Collectors;

@Service
public class MaintenanceService {

    public static final int MAX_PAGE_SIZE = 100;

    /**
     * How far ahead a service counts as due soon. Public because the dashboard and
     * the alerts feed both report on it, and a badge saying 7 over a list of 5
     * would be two windows pretending to be one.
     */
    public static final int DUE_SOON_WINDOW_DAYS = 30;

    /** A history reads newest service first. */
    public static final String DEFAULT_SORT_BY = "serviceDate";
    public static final String DEFAULT_SORT_DIR = "desc";

    public static final Set<String> SORTABLE_FIELDS = Set.of(
            "id", "serviceDate", "maintenanceType", "cost", "workshopName",
            "odometerReading", "nextServiceDate", "vehicleNumber", "createdAt", "updatedAt");

    /** {@code vehicleNumber} lives on the vehicle, not on the record. */
    private static final Map<String, String> SORT_PATHS =
            Map.of("vehicleNumber", "vehicle.vehicleNumber");

    private final MaintenanceRecordRepository maintenanceRepository;
    private final VehicleRepository vehicleRepository;

    public MaintenanceService(MaintenanceRecordRepository maintenanceRepository,
                              VehicleRepository vehicleRepository) {
        this.maintenanceRepository = maintenanceRepository;
        this.vehicleRepository = vehicleRepository;
    }

    /**
     * The services due by {@code until}, at most one per vehicle: the plan made at
     * that vehicle's most recent service. Overdue ones are included - the query
     * asks for dates up to {@code until}, not between today and it - so a caller
     * wanting only the future filters by date.
     *
     * <p>Entities rather than responses, because the two callers need different
     * things from them: the dashboard a count, the alerts feed an alert.
     */
    @Transactional(readOnly = true)
    public List<MaintenanceRecord> dueBy(LocalDate until) {
        // Two records can share a vehicle's latest service date, and both come back
        // from the query. The later-entered one is the one that stands, so a vehicle
        // appears once rather than twice with contradictory plans.
        Map<Long, MaintenanceRecord> newestPerVehicle = new LinkedHashMap<>();
        for (MaintenanceRecord record : maintenanceRepository.findDueByOnLatestRecord(until)) {
            newestPerVehicle.merge(record.getVehicle().getId(), record,
                    (kept, other) -> kept.getId() >= other.getId() ? kept : other);
        }
        return List.copyOf(newestPerVehicle.values());
    }

    /** One vehicle's history, most recent service first. */
    @Transactional(readOnly = true)
    public Page<MaintenanceRecordResponse> getHistory(Long vehicleId, int page, int size,
                                                      String sortBy, String sortDir) {
        requireVehicle(vehicleId);
        Pageable pageable = resolvePageable(page, size, sortBy, sortDir);
        return maintenanceRepository.findByVehicleId(vehicleId, pageable)
                .map(MaintenanceRecordResponse::from);
    }

    /** Every record in the fleet, narrowed by the filter. */
    @Transactional(readOnly = true)
    public Page<MaintenanceRecordResponse> getRecords(int page, int size, String sortBy,
                                                      String sortDir, MaintenanceFilter filter) {
        validateRange(filter);
        Pageable pageable = resolvePageable(page, size, sortBy, sortDir);
        return maintenanceRepository
                .findAll(MaintenanceSpecifications.matching(filter), pageable)
                .map(MaintenanceRecordResponse::from);
    }

    @Transactional(readOnly = true)
    public MaintenanceRecordResponse getRecord(Long vehicleId, Long recordId) {
        return MaintenanceRecordResponse.from(findEntity(vehicleId, recordId));
    }

    @Transactional
    public MaintenanceRecordResponse createRecord(Long vehicleId, MaintenanceRecord details) {
        Vehicle vehicle = requireVehicle(vehicleId);
        validateDates(details);

        MaintenanceRecord record = new MaintenanceRecord();
        record.setVehicle(vehicle);
        copyFields(details, record);
        advanceOdometer(vehicle, record.getOdometerReading());

        return MaintenanceRecordResponse.from(maintenanceRepository.save(record));
    }

    @Transactional
    public MaintenanceRecordResponse updateRecord(Long vehicleId, Long recordId,
                                                  MaintenanceRecord details) {
        MaintenanceRecord existing = findEntity(vehicleId, recordId);
        validateDates(details);
        copyFields(details, existing);
        advanceOdometer(existing.getVehicle(), existing.getOdometerReading());
        return MaintenanceRecordResponse.from(maintenanceRepository.save(existing));
    }

    @Transactional
    public void deleteRecord(Long vehicleId, Long recordId) {
        maintenanceRepository.delete(findEntity(vehicleId, recordId));
    }

    /** Clears the history of a vehicle being deleted, which the foreign key requires. */
    @Transactional
    public void deleteAllForVehicle(Long vehicleId) {
        maintenanceRepository.deleteByVehicleId(vehicleId);
    }

    private void copyFields(MaintenanceRecord from, MaintenanceRecord to) {
        to.setServiceDate(from.getServiceDate());
        to.setMaintenanceType(from.getMaintenanceType());
        to.setCost(from.getCost());
        to.setWorkshopName(from.getWorkshopName());
        to.setWorkshopContact(from.getWorkshopContact());
        to.setOdometerReading(from.getOdometerReading());
        to.setNextServiceDate(from.getNextServiceDate());
        to.setNotes(from.getNotes());
    }

    /**
     * Moves the vehicle's odometer forward to a service reading, and only forward.
     *
     * <p>Services are often entered out of order - a workshop slip from three months
     * ago gets typed in today - and taking the latest entry as the current reading
     * would rewind the vehicle. So a reading at or below what the vehicle already
     * shows is recorded on the service and changes nothing else; correcting the
     * vehicle's own figure is done through the vehicle, not by back-dating a service.
     */
    private void advanceOdometer(Vehicle vehicle, Integer reading) {
        if (reading == null) {
            return;
        }
        Integer current = vehicle.getCurrentOdometer();
        if (current == null || reading > current) {
            vehicle.setCurrentOdometer(reading);
            vehicleRepository.save(vehicle);
        }
    }

    private void validateDates(MaintenanceRecord details) {
        if (details.getNextServiceDate() != null && details.getServiceDate() != null
                && details.getNextServiceDate().isBefore(details.getServiceDate())) {
            throw new IllegalArgumentException(
                    "Next service date must not be before the service date");
        }
    }

    private void validateRange(MaintenanceFilter filter) {
        if (filter.from() != null && filter.to() != null && filter.to().isBefore(filter.from())) {
            throw new IllegalArgumentException("'to' must not be before 'from'");
        }
    }

    private Pageable resolvePageable(int page, int size, String sortBy, String sortDir) {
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
        return PageRequest.of(page, size, resolveSort(sortBy, sortDir));
    }

    private Sort resolveSort(String sortBy, String sortDir) {
        if (sortBy == null || sortBy.isBlank()) {
            // A history reads newest first; id breaks ties between two services on one day.
            return Sort.by(Sort.Order.desc("serviceDate"), Sort.Order.desc("id"));
        }

        String field = sortBy.trim();
        if (!SORTABLE_FIELDS.contains(field)) {
            String allowed = SORTABLE_FIELDS.stream().sorted().collect(Collectors.joining(", "));
            throw new IllegalArgumentException(
                    "Cannot sort by '" + field + "'. Allowed values: " + allowed);
        }

        String direction = (sortDir == null || sortDir.isBlank()) ? "desc" : sortDir.trim();
        if (!direction.equalsIgnoreCase("asc") && !direction.equalsIgnoreCase("desc")) {
            throw new IllegalArgumentException(
                    "Invalid value '" + sortDir + "' for sortDir. Allowed values: asc, desc");
        }

        // NULLS LAST in both directions: an unknown value must never lead a sorted
        // list. PostgreSQL would otherwise put nulls first on a descending sort.
        return Sort.by(new Sort.Order(Sort.Direction.fromString(direction),
                SORT_PATHS.getOrDefault(field, field)).nullsLast());
    }

    private Vehicle requireVehicle(Long vehicleId) {
        return vehicleRepository.findById(vehicleId)
                .orElseThrow(() -> new ResourceNotFoundException(
                        "Vehicle not found with id: " + vehicleId));
    }

    private MaintenanceRecord findEntity(Long vehicleId, Long recordId) {
        requireVehicle(vehicleId);
        return maintenanceRepository.findByIdAndVehicleId(recordId, vehicleId)
                .orElseThrow(() -> new ResourceNotFoundException(
                        "Maintenance record not found with id: " + recordId));
    }
}
