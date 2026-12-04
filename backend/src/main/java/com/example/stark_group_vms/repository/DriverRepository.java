package com.example.stark_group_vms.repository;

import com.example.stark_group_vms.entity.Driver;
import com.example.stark_group_vms.enums.DriverStatus;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.JpaSpecificationExecutor;
import org.springframework.stereotype.Repository;

import java.time.LocalDate;
import java.util.List;

@Repository
public interface DriverRepository extends JpaRepository<Driver, Long>, JpaSpecificationExecutor<Driver> {

    boolean existsByPhoneIgnoreCase(String phone);

    boolean existsByPhoneIgnoreCaseAndIdNot(String phone, Long id);

    boolean existsByLicenceNumberIgnoreCase(String licenceNumber);

    boolean existsByLicenceNumberIgnoreCaseAndIdNot(String licenceNumber, Long id);

    long countByStatus(DriverStatus status);

    // The licence expiry counts, with the same boundaries DocumentExpiryStatus
    // derives from: before today is expired, and the window's last day still counts.
    long countByLicenceExpiryDateIsNull();

    long countByLicenceExpiryDateBefore(LocalDate date);

    long countByLicenceExpiryDateBetween(LocalDate from, LocalDate to);

    long countByLicenceExpiryDateAfter(LocalDate date);

    /**
     * The drivers whose licence has lapsed or lapses by {@code until}. See
     * {@code VehicleDocumentRepository} for why both cases come from one query.
     */
    List<Driver> findByLicenceExpiryDateIsNotNullAndLicenceExpiryDateLessThanEqual(
            LocalDate until);
}
