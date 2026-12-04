package com.example.stark_group_vms.repository;

import com.example.stark_group_vms.entity.Driver;
import com.example.stark_group_vms.enums.DriverStatus;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.JpaSpecificationExecutor;
import org.springframework.stereotype.Repository;

@Repository
public interface DriverRepository extends JpaRepository<Driver, Long>, JpaSpecificationExecutor<Driver> {

    boolean existsByPhoneIgnoreCase(String phone);

    boolean existsByPhoneIgnoreCaseAndIdNot(String phone, Long id);

    boolean existsByLicenceNumberIgnoreCase(String licenceNumber);

    boolean existsByLicenceNumberIgnoreCaseAndIdNot(String licenceNumber, Long id);

    long countByStatus(DriverStatus status);
}
