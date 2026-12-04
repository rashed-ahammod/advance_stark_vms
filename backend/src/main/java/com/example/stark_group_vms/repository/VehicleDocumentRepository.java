package com.example.stark_group_vms.repository;

import com.example.stark_group_vms.entity.VehicleDocument;
import org.springframework.data.domain.Page;
import org.springframework.data.domain.Pageable;
import org.springframework.data.jpa.repository.EntityGraph;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.JpaSpecificationExecutor;
import org.springframework.data.jpa.domain.Specification;
import org.springframework.stereotype.Repository;

import java.time.LocalDate;
import java.util.Optional;

@Repository
public interface VehicleDocumentRepository extends JpaRepository<VehicleDocument, Long>,
        JpaSpecificationExecutor<VehicleDocument> {

    /**
     * The vehicle is fetched with the documents. Every response names the vehicle,
     * and without this each row in a page would trigger its own select.
     */
    @Override
    @EntityGraph(attributePaths = "vehicle")
    Page<VehicleDocument> findAll(Specification<VehicleDocument> specification, Pageable pageable);

    @EntityGraph(attributePaths = "vehicle")
    Page<VehicleDocument> findByVehicleId(Long vehicleId, Pageable pageable);

    /** Scoped by vehicle so a document cannot be read through the wrong vehicle's URL. */
    Optional<VehicleDocument> findByIdAndVehicleId(Long id, Long vehicleId);

    long countByVehicleId(Long vehicleId);

    void deleteByVehicleId(Long vehicleId);

    // The dashboard's expiry counts. Expressed as plain date comparisons, which is
    // exactly what DocumentExpiryStatus derives its answer from, so a count can
    // never disagree with the status shown on a document.
    long countByExpiryDateIsNull();

    long countByExpiryDateBefore(LocalDate date);

    long countByExpiryDateBetween(LocalDate from, LocalDate to);

    long countByExpiryDateAfter(LocalDate date);
}
