package com.example.stark_group_vms.repository;

import com.example.stark_group_vms.entity.VehicleDocumentFile;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.stereotype.Repository;

@Repository
public interface VehicleDocumentFileRepository extends JpaRepository<VehicleDocumentFile, Long> {

    void deleteByIdIn(Iterable<Long> ids);
}
