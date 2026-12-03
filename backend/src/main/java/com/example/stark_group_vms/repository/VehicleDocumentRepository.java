package com.example.stark_group_vms.repository;

import com.example.stark_group_vms.entity.VehicleDocument;
import org.springframework.data.domain.Page;
import org.springframework.data.domain.Pageable;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.stereotype.Repository;

import java.util.Optional;

@Repository
public interface VehicleDocumentRepository extends JpaRepository<VehicleDocument, Long> {

    Page<VehicleDocument> findByVehicleId(Long vehicleId, Pageable pageable);

    /** Scoped by vehicle so a document cannot be read through the wrong vehicle's URL. */
    Optional<VehicleDocument> findByIdAndVehicleId(Long id, Long vehicleId);

    long countByVehicleId(Long vehicleId);

    void deleteByVehicleId(Long vehicleId);
}
