package com.example.stark_group_vms.repository;

import com.example.stark_group_vms.entity.DriverPhoto;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.stereotype.Repository;

@Repository
public interface DriverPhotoRepository extends JpaRepository<DriverPhoto, Long> {
}
