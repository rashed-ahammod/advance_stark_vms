package com.example.stark_group_vms.repository;

import com.example.stark_group_vms.entity.DriverAssignment;
import org.springframework.data.domain.Page;
import org.springframework.data.domain.Pageable;
import org.springframework.data.jpa.domain.Specification;
import org.springframework.data.jpa.repository.EntityGraph;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.JpaSpecificationExecutor;
import org.springframework.stereotype.Repository;

import java.util.List;
import java.util.Optional;

@Repository
public interface DriverAssignmentRepository extends JpaRepository<DriverAssignment, Long>,
        JpaSpecificationExecutor<DriverAssignment> {

    /**
     * The vehicle is fetched with the rows: every response names it, and without
     * this each row in a page would trigger its own select.
     */
    @Override
    @EntityGraph(attributePaths = "vehicle")
    Page<DriverAssignment> findAll(Specification<DriverAssignment> specification,
                                   Pageable pageable);

    /** The vehicle's open spell, if it has one. There is at most one. */
    Optional<DriverAssignment> findByVehicleIdAndReleasedAtIsNull(Long vehicleId);

    List<DriverAssignment> findByVehicleId(Long vehicleId);

    long countByVehicleId(Long vehicleId);

    List<DriverAssignment> findByDriverId(Long driverId);

    void deleteByVehicleId(Long vehicleId);
}
