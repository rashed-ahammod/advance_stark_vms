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
import java.util.List;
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

    /** Every document of a vehicle, archive included; used when the vehicle is deleted. */
    @EntityGraph(attributePaths = "vehicle")
    Page<VehicleDocument> findByVehicleId(Long vehicleId, Pageable pageable);

    /** The vehicle's current papers: those nothing has replaced. */
    @EntityGraph(attributePaths = "vehicle")
    Page<VehicleDocument> findByVehicleIdAndSupersededByIsNull(Long vehicleId, Pageable pageable);

    /** The vehicle's archive: the papers a renewal replaced. */
    @EntityGraph(attributePaths = "vehicle")
    Page<VehicleDocument> findByVehicleIdAndSupersededByIsNotNull(Long vehicleId,
                                                                 Pageable pageable);

    /**
     * The papers this one replaced. At most one, since renewing an already renewed
     * document is refused, but returned as a list so deleting cannot fail on a row
     * that should not exist.
     */
    List<VehicleDocument> findBySupersededById(Long supersededById);

    /** Scoped by vehicle so a document cannot be read through the wrong vehicle's URL. */
    Optional<VehicleDocument> findByIdAndVehicleId(Long id, Long vehicleId);

    long countByVehicleId(Long vehicleId);

    long countByVehicleIdAndSupersededByIsNotNull(Long vehicleId);

    /**
     * One vehicle's current papers, all of them. A vehicle has a handful, so the
     * overview reads them once and counts the buckets in Java rather than running
     * a count query per bucket.
     */
    @EntityGraph(attributePaths = "vehicle")
    List<VehicleDocument> findByVehicleIdAndSupersededByIsNull(Long vehicleId);

    void deleteByVehicleId(Long vehicleId);

    // The dashboard's expiry counts. Expressed as plain date comparisons, which is
    // exactly what DocumentExpiryStatus derives its answer from, so a count can
    // never disagree with the status shown on a document.
    //
    // All of them are restricted to current papers: a renewed insurance did expire,
    // but it is not a problem any more, and counting it would mean the fleet's
    // expired figure could never fall.
    long countBySupersededByIsNull();

    long countBySupersededByIsNotNull();

    long countBySupersededByIsNullAndExpiryDateIsNull();

    long countBySupersededByIsNullAndExpiryDateBefore(LocalDate date);

    long countBySupersededByIsNullAndExpiryDateBetween(LocalDate from, LocalDate to);

    long countBySupersededByIsNullAndExpiryDateAfter(LocalDate date);

    /**
     * The current papers that have expired or expire by {@code until} - one query
     * for both, because the alerts feed decides which is which from the date it
     * already has. Papers with no expiry date never lapse, so they are excluded in
     * the database rather than filtered out afterwards.
     */
    @EntityGraph(attributePaths = "vehicle")
    List<VehicleDocument> findBySupersededByIsNullAndExpiryDateIsNotNullAndExpiryDateLessThanEqual(
            LocalDate until);
}
