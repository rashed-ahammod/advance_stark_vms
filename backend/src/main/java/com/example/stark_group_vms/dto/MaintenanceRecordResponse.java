package com.example.stark_group_vms.dto;

import com.example.stark_group_vms.entity.MaintenanceRecord;
import com.example.stark_group_vms.enums.MaintenanceType;

import java.math.BigDecimal;
import java.time.LocalDate;
import java.time.LocalDateTime;

public record MaintenanceRecordResponse(
        Long id,
        Long vehicleId,
        String vehicleNumber,
        LocalDate serviceDate,
        MaintenanceType maintenanceType,
        BigDecimal cost,
        String workshopName,
        String workshopContact,
        Integer odometerReading,
        LocalDate nextServiceDate,
        String notes,
        LocalDateTime createdAt,
        LocalDateTime updatedAt
) {
    public static MaintenanceRecordResponse from(MaintenanceRecord record) {
        return new MaintenanceRecordResponse(
                record.getId(),
                record.getVehicle().getId(),
                record.getVehicle().getVehicleNumber(),
                record.getServiceDate(),
                record.getMaintenanceType(),
                record.getCost(),
                record.getWorkshopName(),
                record.getWorkshopContact(),
                record.getOdometerReading(),
                record.getNextServiceDate(),
                record.getNotes(),
                record.getCreatedAt(),
                record.getUpdatedAt()
        );
    }
}
