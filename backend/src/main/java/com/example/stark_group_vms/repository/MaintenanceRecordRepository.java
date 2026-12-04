package com.example.stark_group_vms.repository;

import com.example.stark_group_vms.entity.MaintenanceRecord;
import org.springframework.data.domain.Page;
import org.springframework.data.domain.Pageable;
import org.springframework.data.jpa.domain.Specification;
import org.springframework.data.jpa.repository.EntityGraph;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.JpaSpecificationExecutor;
import org.springframework.data.jpa.repository.Query;
import org.springframework.data.repository.query.Param;
import org.springframework.stereotype.Repository;

import java.math.BigDecimal;
import java.time.LocalDate;
import java.util.List;
import java.util.Optional;

@Repository
public interface MaintenanceRecordRepository extends JpaRepository<MaintenanceRecord, Long>,
        JpaSpecificationExecutor<MaintenanceRecord> {

    /** The vehicle is fetched with the records; every response names it. */
    @Override
    @EntityGraph(attributePaths = "vehicle")
    Page<MaintenanceRecord> findAll(Specification<MaintenanceRecord> specification,
                                    Pageable pageable);

    @EntityGraph(attributePaths = "vehicle")
    Page<MaintenanceRecord> findByVehicleId(Long vehicleId, Pageable pageable);

    /** Scoped by vehicle so a record cannot be read through the wrong vehicle's URL. */
    Optional<MaintenanceRecord> findByIdAndVehicleId(Long id, Long vehicleId);

    void deleteByVehicleId(Long vehicleId);

    long countByVehicleId(Long vehicleId);

    long countByServiceDateGreaterThanEqual(LocalDate from);

    long countByNextServiceDateBetween(LocalDate from, LocalDate to);

    Optional<MaintenanceRecord> findTopByOrderByServiceDateDesc();

    /**
     * One vehicle's most recent service. Ordered by id as well as date, so two
     * services entered for the same day resolve to the later-entered one - the
     * same tie-break {@code MaintenanceService.dueBy} applies fleet-wide.
     */
    @EntityGraph(attributePaths = "vehicle")
    Optional<MaintenanceRecord> findTopByVehicleIdOrderByServiceDateDescIdDesc(Long vehicleId);

    /**
     * The sums, and the one query a derived name cannot express. A sum cannot be
     * written as a derived method name, and loading every record to add them up in Java would
     * get slower with every service ever recorded. Both are JPQL over the entity
     * model, not native SQL, so nothing here is tied to PostgreSQL. COALESCE keeps
     * an empty fleet returning zero rather than null.
     */
    @Query("select coalesce(sum(record.cost), 0) from MaintenanceRecord record")
    BigDecimal sumCost();

    @Query("select coalesce(sum(record.cost), 0) from MaintenanceRecord record "
            + "where record.serviceDate >= :from")
    BigDecimal sumCostSince(@Param("from") LocalDate from);

    @Query("select coalesce(sum(record.cost), 0) from MaintenanceRecord record "
            + "where record.vehicle.id = :vehicleId")
    BigDecimal sumCostForVehicle(@Param("vehicleId") Long vehicleId);

    /**
     * Services due by {@code until}, counting only each vehicle's **newest**
     * record.
     *
     * <p>This restriction is the whole point of the query. A next service date is
     * a plan made at the last service; once the vehicle has been serviced again,
     * the old plan is history. Without the subquery, a vehicle serviced every
     * month would report every past plan as overdue for ever - the same mistake as
     * counting a renewed insurance paper among the expired ones.
     *
     * <p>Two records can share a vehicle's latest service date, so the caller
     * keeps one per vehicle; see {@code MaintenanceService.dueBy}.
     */
    @Query("select record from MaintenanceRecord record join fetch record.vehicle "
            + "where record.nextServiceDate is not null "
            + "and record.nextServiceDate <= :until "
            + "and record.serviceDate = ("
            + "  select max(latest.serviceDate) from MaintenanceRecord latest "
            + "  where latest.vehicle = record.vehicle)")
    List<MaintenanceRecord> findDueByOnLatestRecord(@Param("until") LocalDate until);
}
