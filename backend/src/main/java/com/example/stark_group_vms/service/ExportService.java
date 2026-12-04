package com.example.stark_group_vms.service;

import com.example.stark_group_vms.config.ExportProperties;
import com.example.stark_group_vms.dto.AssignmentFilter;
import com.example.stark_group_vms.dto.CsvExport;
import com.example.stark_group_vms.dto.DocumentFilter;
import com.example.stark_group_vms.dto.DriverAssignmentResponse;
import com.example.stark_group_vms.dto.DriverFilter;
import com.example.stark_group_vms.dto.DriverResponse;
import com.example.stark_group_vms.dto.MaintenanceFilter;
import com.example.stark_group_vms.dto.MaintenanceRecordResponse;
import com.example.stark_group_vms.dto.VehicleDocumentResponse;
import com.example.stark_group_vms.dto.VehicleFilter;
import com.example.stark_group_vms.dto.VehicleResponse;
import org.springframework.data.domain.Page;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Isolation;
import org.springframework.transaction.annotation.Transactional;

import java.nio.charset.StandardCharsets;
import java.time.LocalDate;
import java.util.Arrays;
import java.util.List;
import java.util.function.Function;
import java.util.function.IntFunction;

/**
 * The lists, as CSV.
 *
 * <p>Every row comes from the service that owns that list, with the caller's own
 * filter and sort - not from a second query written for export. A download that
 * disagreed with the screen it was taken from would be worse than no download,
 * because a spreadsheet gets forwarded and acted on long after the screen is
 * closed.
 *
 * <p>Exports are capped rather than truncated. See {@code ExportProperties}.
 */
@Service
public class ExportService {

    private final VehicleService vehicleService;
    private final DriverService driverService;
    private final VehicleDocumentService documentService;
    private final MaintenanceService maintenanceService;
    private final AssignmentService assignmentService;
    private final ExportProperties exportProperties;

    public ExportService(VehicleService vehicleService,
                         DriverService driverService,
                         VehicleDocumentService documentService,
                         MaintenanceService maintenanceService,
                         AssignmentService assignmentService,
                         ExportProperties exportProperties) {
        this.vehicleService = vehicleService;
        this.driverService = driverService;
        this.documentService = documentService;
        this.maintenanceService = maintenanceService;
        this.assignmentService = assignmentService;
        this.exportProperties = exportProperties;
    }

    @Transactional(readOnly = true, isolation = Isolation.REPEATABLE_READ)
    public CsvExport exportVehicles(String sortBy, String sortDir, VehicleFilter filter) {
        return build("vehicles",
                List.of("id", "vehicleNumber", "vehicleType", "brand", "model",
                        "manufacturingYear", "color", "fuelType", "seatingCapacity",
                        "currentOdometer", "hasPhoto", "driverId", "driverName", "driverPhone",
                        "status", "createdAt", "updatedAt"),
                (VehicleResponse vehicle) -> Arrays.asList(
                        vehicle.id(), vehicle.vehicleNumber(), vehicle.vehicleType(),
                        vehicle.brand(), vehicle.model(), vehicle.manufacturingYear(),
                        vehicle.color(), vehicle.fuelType(),
                        vehicle.seatingCapacity(), vehicle.currentOdometer(),
                        vehicle.hasPhoto(), vehicle.driverId(),
                        vehicle.driverName(), vehicle.driverPhone(),
                        vehicle.status(), vehicle.createdAt(), vehicle.updatedAt()),
                page -> vehicleService.getVehicles(page, pageSize(), sortBy, sortDir, filter));
    }

    @Transactional(readOnly = true, isolation = Isolation.REPEATABLE_READ)
    public CsvExport exportDrivers(String sortBy, String sortDir, DriverFilter filter) {
        return build("drivers",
                List.of("id", "fullName", "phone", "licenceNumber", "licenceExpiryDate",
                        "licenceExpiryStatus", "daysUntilLicenceExpiry", "nationalId",
                        "dateOfBirth", "email", "address", "joiningDate", "hasPhoto", "status",
                        "createdAt", "updatedAt"),
                (DriverResponse driver) -> Arrays.asList(
                        driver.id(), driver.fullName(), driver.phone(), driver.licenceNumber(),
                        driver.licenceExpiryDate(), driver.licenceExpiryStatus(),
                        driver.daysUntilLicenceExpiry(), driver.nationalId(),
                        driver.dateOfBirth(), driver.email(),
                        driver.address(), driver.joiningDate(),
                        driver.hasPhoto(), driver.status(), driver.createdAt(),
                        driver.updatedAt()),
                page -> driverService.getDrivers(page, pageSize(), sortBy, sortDir, filter));
    }

    @Transactional(readOnly = true, isolation = Isolation.REPEATABLE_READ)
    public CsvExport exportDocuments(String sortBy, String sortDir, DocumentFilter filter) {
        return build("documents",
                List.of("id", "vehicleId", "vehicleNumber", "documentType", "documentNumber",
                        "issueDate", "expiryDate", "expiryStatus", "daysUntilExpiry", "fileName",
                        "contentType", "fileSize", "notes", "archived", "supersededById",
                        "uploadedAt", "updatedAt"),
                (VehicleDocumentResponse document) -> Arrays.asList(
                        document.id(), document.vehicleId(), document.vehicleNumber(),
                        document.documentType(), document.documentNumber(),
                        document.issueDate(), document.expiryDate(),
                        document.expiryStatus(), document.daysUntilExpiry(),
                        document.fileName(), document.contentType(), document.fileSize(),
                        document.notes(), document.archived(),
                        document.supersededById(), document.uploadedAt(),
                        document.updatedAt()),
                page -> documentService.getAllDocuments(page, pageSize(), sortBy, sortDir,
                        filter));
    }

    @Transactional(readOnly = true, isolation = Isolation.REPEATABLE_READ)
    public CsvExport exportMaintenance(String sortBy, String sortDir, MaintenanceFilter filter) {
        return build("maintenance",
                List.of("id", "vehicleId", "vehicleNumber", "serviceDate", "maintenanceType",
                        "cost", "workshopName", "workshopContact", "odometerReading",
                        "nextServiceDate", "notes", "createdAt", "updatedAt"),
                (MaintenanceRecordResponse record) -> Arrays.asList(
                        record.id(), record.vehicleId(), record.vehicleNumber(),
                        record.serviceDate(), record.maintenanceType(), record.cost(),
                        record.workshopName(), record.workshopContact(),
                        record.odometerReading(), record.nextServiceDate(),
                        record.notes(), record.createdAt(), record.updatedAt()),
                page -> maintenanceService.getRecords(page, pageSize(), sortBy, sortDir, filter));
    }

    @Transactional(readOnly = true, isolation = Isolation.REPEATABLE_READ)
    public CsvExport exportAssignments(String sortBy, String sortDir, AssignmentFilter filter) {
        return build("assignments",
                List.of("id", "vehicleId", "vehicleNumber", "driverId", "driverName",
                        "assignedAt", "releasedAt", "active", "days"),
                (DriverAssignmentResponse assignment) -> Arrays.asList(
                        assignment.id(), assignment.vehicleId(), assignment.vehicleNumber(),
                        assignment.driverId(), assignment.driverName(),
                        assignment.assignedAt(), assignment.releasedAt(),
                        assignment.active(), assignment.days()),
                page -> assignmentService.getAssignments(page, pageSize(), sortBy, sortDir,
                        filter));
    }

    /**
     * Reads the list a page at a time and writes the rows as they arrive.
     *
     * <p>The first page carries {@code totalElements}, so the size of the export is
     * known before anything is written and an export that is too large is refused
     * rather than begun.
     */
    private <T> CsvExport build(String name, List<String> header, Function<T, List<?>> row,
                                IntFunction<Page<T>> fetch) {
        CsvWriter writer = new CsvWriter();
        writer.writeRow(header);

        Page<T> first = fetch.apply(0);
        long total = first.getTotalElements();
        if (total > exportProperties.getMaxRows()) {
            throw new IllegalArgumentException("This export would contain " + total
                    + " rows, which is more than the limit of " + exportProperties.getMaxRows()
                    + ". Narrow it with the filters and try again");
        }

        Page<T> current = first;
        while (true) {
            current.getContent().forEach(item -> writer.writeRow(row.apply(item)));
            if (!current.hasNext()) {
                break;
            }
            current = fetch.apply(current.getNumber() + 1);
        }

        byte[] body = writer.build().getBytes(StandardCharsets.UTF_8);
        byte[] content = new byte[CsvWriter.BYTE_ORDER_MARK.length + body.length];
        System.arraycopy(CsvWriter.BYTE_ORDER_MARK, 0, content, 0,
                CsvWriter.BYTE_ORDER_MARK.length);
        System.arraycopy(body, 0, content, CsvWriter.BYTE_ORDER_MARK.length, body.length);

        return new CsvExport(name + "-" + LocalDate.now() + ".csv", content);
    }

    /**
     * The configured read size, never above what the lists themselves accept. An
     * export is built by paging through the list services, so asking them for more
     * than their own cap would make every export fail with the page-size error -
     * a misconfiguration that would look like a broken feature.
     */
    private int pageSize() {
        return Math.max(1, Math.min(exportProperties.getPageSize(), LIST_PAGE_SIZE_CAP));
    }

    /** The smallest cap among the lists an export reads from. */
    private static final int LIST_PAGE_SIZE_CAP = Math.min(
            Math.min(VehicleService.MAX_PAGE_SIZE, DriverService.MAX_PAGE_SIZE),
            Math.min(VehicleDocumentService.MAX_PAGE_SIZE,
                    Math.min(MaintenanceService.MAX_PAGE_SIZE,
                            AssignmentService.MAX_PAGE_SIZE)));
}
