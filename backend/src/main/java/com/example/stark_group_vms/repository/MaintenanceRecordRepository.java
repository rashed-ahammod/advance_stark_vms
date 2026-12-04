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

    long countByServiceDateGreaterThanEqual(LocalDate from);

    long countByNextServiceDateBetween(LocalDate from, LocalDate to);

    Optional<MaintenanceRecord> findTopByOrderByServiceDateDesc();

    /**
     * The only two query strings in the codebase. A sum cannot be expressed as a
     * derived method name, and loading every record to add them up in Java would
     * get slower with every service ever recorded. Both are JPQL over the entity
     * model, not native SQL, so nothing here is tied to PostgreSQL. COALESCE keeps
     * an empty fleet returning zero rather than null.
     */
    @Query("select coalesce(sum(record.cost), 0) from MaintenanceRecord record")
    BigDecimal sumCost();

    @Query("select coalesce(sum(record.cost), 0) from MaintenanceRecord record "
            + "where record.serviceDate >= :from")
    BigDecimal sumCostSince(@Param("from") LocalDate from);
}
