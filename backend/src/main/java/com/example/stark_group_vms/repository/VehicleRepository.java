package com.example.stark_group_vms.repository;

import com.example.stark_group_vms.entity.Vehicle;
import com.example.stark_group_vms.enums.VehicleStatus;
import org.springframework.data.jpa.repository.EntityGraph;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.JpaSpecificationExecutor;
import org.springframework.stereotype.Repository;

import java.util.List;
import java.util.Optional;

@Repository
public interface VehicleRepository extends JpaRepository<Vehicle, Long>, JpaSpecificationExecutor<Vehicle> {

    boolean existsByVehicleNumberIgnoreCase(String vehicleNumber);

    boolean existsByVehicleNumberIgnoreCaseAndIdNot(String vehicleNumber, Long id);

    boolean existsByDriverId(Long driverId);

    boolean existsByDriverIdAndIdNot(Long driverId, Long id);

    Optional<Vehicle> findByDriverId(Long driverId);

    long countByStatus(VehicleStatus status);

    long countByDriverIsNull();

    long countByDriverIsNotNull();

    /**
     * Every vehicle that has a driver, with the driver fetched. One query is what
     * lets the alerts feed name the holder of a vehicle, and the vehicle held by a
     * driver, without a lookup per alert.
     */
    @EntityGraph(attributePaths = "driver")
    List<Vehicle> findByDriverIsNotNull();
}

