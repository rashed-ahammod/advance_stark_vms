package com.example.stark_group_vms.service;

import com.example.stark_group_vms.config.DocumentProperties;
import com.example.stark_group_vms.config.ExportProperties;
import com.example.stark_group_vms.config.PhotoProperties;
import com.example.stark_group_vms.config.StorageProperties;
import com.example.stark_group_vms.dto.MetaResponse;
import com.example.stark_group_vms.dto.MetaResponse.ListMeta;
import com.example.stark_group_vms.enums.DocumentExpiryStatus;
import com.example.stark_group_vms.enums.DocumentType;
import com.example.stark_group_vms.enums.DriverStatus;
import com.example.stark_group_vms.enums.FuelType;
import com.example.stark_group_vms.enums.MaintenanceType;
import com.example.stark_group_vms.enums.VehicleStatus;
import com.example.stark_group_vms.enums.VehicleType;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.util.unit.DataSize;

import java.util.Arrays;
import java.util.List;
import java.util.Set;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertTrue;

/**
 * The point of this endpoint is that a client can trust it instead of restating
 * the API's values, so what these tests guard is that every figure in it is still
 * taken from the thing it describes rather than typed out a second time.
 */
class MetaServiceTest {

    private StorageProperties storageProperties;
    private DocumentProperties documentProperties;
    private PhotoProperties photoProperties;
    private ExportProperties exportProperties;
    private MetaService metaService;

    @BeforeEach
    void setUp() {
        storageProperties = new StorageProperties();
        documentProperties = new DocumentProperties();
        photoProperties = new PhotoProperties();
        exportProperties = new ExportProperties();
        metaService = new MetaService(storageProperties, documentProperties, photoProperties,
                exportProperties);
    }

    private static List<String> names(Enum<?>[] values) {
        return Arrays.stream(values).map(Enum::name).toList();
    }

    @Test
    void everyEnumIsReportedWholeAndInDeclarationOrder() {
        MetaResponse.Enums enums = metaService.getMeta().enums();

        assertEquals(names(VehicleType.values()), enums.vehicleType());
        assertEquals(names(FuelType.values()), enums.fuelType());
        assertEquals(names(VehicleStatus.values()), enums.vehicleStatus());
        assertEquals(names(DriverStatus.values()), enums.driverStatus());
        assertEquals(names(DocumentType.values()), enums.documentType());
        assertEquals(names(MaintenanceType.values()), enums.maintenanceType());
        assertEquals(names(DocumentExpiryStatus.values()), enums.expiryStatus());
    }

    /** Adding an enum value must reach a client without anything else changing. */
    @Test
    void theEnumListsAreNotHardCodedLengths() {
        MetaResponse.Enums enums = metaService.getMeta().enums();

        assertEquals(VehicleType.values().length, enums.vehicleType().size());
        assertEquals(MaintenanceType.values().length, enums.maintenanceType().size());
    }

    @Test
    void theTransitionMatrixMatchesTheEnumsOwnRules() {
        var matrix = metaService.getMeta().vehicleStatusTransitions();

        assertEquals(VehicleStatus.values().length, matrix.size());
        for (VehicleStatus status : VehicleStatus.values()) {
            assertEquals(status.allowedTransitions().stream().sorted().toList(),
                    matrix.get(status), "transitions reported for " + status);
        }
    }

    @Test
    void theSortableFieldsAreTheOnesTheServicesEnforce() {
        MetaResponse.Lists lists = metaService.getMeta().lists();

        assertEquals(sorted(VehicleService.SORTABLE_FIELDS), lists.vehicles().sortableFields());
        assertEquals(sorted(DriverService.SORTABLE_FIELDS), lists.drivers().sortableFields());
        assertEquals(sorted(VehicleDocumentService.SORTABLE_FIELDS),
                lists.documents().sortableFields());
        assertEquals(sorted(MaintenanceService.SORTABLE_FIELDS),
                lists.maintenance().sortableFields());
        assertEquals(sorted(AssignmentService.SORTABLE_FIELDS),
                lists.assignments().sortableFields());
    }

    private static List<String> sorted(Set<String> fields) {
        return fields.stream().sorted().toList();
    }

    /**
     * A client that reads the default and sends it back must not get a 400, so the
     * reported default has to be a field the same list accepts.
     */
    @Test
    void everyReportedDefaultSortFieldIsItselfSortable() {
        MetaResponse.Lists lists = metaService.getMeta().lists();

        for (ListMeta list : List.of(lists.vehicles(), lists.drivers(),
                lists.documents(), lists.maintenance(), lists.assignments())) {
            assertTrue(list.sortableFields().contains(list.defaultSortBy()),
                    "default sort '" + list.defaultSortBy() + "' is not in " + list.sortableFields());
            assertTrue(List.of("asc", "desc").contains(list.defaultSortDir()),
                    list.defaultSortDir());
        }
    }

    @Test
    void theListDefaultsAreTheOnesEachListActuallyUses() {
        MetaResponse.Lists lists = metaService.getMeta().lists();

        assertEquals("id", lists.vehicles().defaultSortBy());
        assertEquals("desc", lists.vehicles().defaultSortDir());
        // Documents lead with whatever lapses soonest, not with the newest row.
        assertEquals("expiryDate", lists.documents().defaultSortBy());
        assertEquals("asc", lists.documents().defaultSortDir());
        assertEquals("serviceDate", lists.maintenance().defaultSortBy());
        assertEquals("desc", lists.maintenance().defaultSortDir());
        assertEquals("assignedAt", lists.assignments().defaultSortBy());
        assertEquals("desc", lists.assignments().defaultSortDir());
    }

    @Test
    void theLimitsComeFromConfigurationRatherThanTheCode() {
        storageProperties.setMaxFileSize(DataSize.ofMegabytes(2));
        storageProperties.setAllowedContentTypes(List.of("application/pdf"));
        documentProperties.setExpiryWarningDays(7);
        photoProperties.setMaxFileSize(DataSize.ofKilobytes(512));
        photoProperties.setAllowedContentTypes(List.of("image/jpeg"));

        MetaResponse.Limits limits = metaService.getMeta().limits();

        assertEquals(2L * 1024 * 1024, limits.maxDocumentSizeBytes());
        assertEquals("2 MB", limits.maxDocumentSize());
        assertEquals(List.of("application/pdf"), limits.allowedDocumentContentTypes());
        assertEquals(7, limits.documentExpiryWarningDays());

        // The photo limits are their own, not the document ones: a client that
        // checked an upload against the wrong pair would be refused by the server.
        assertEquals(512L * 1024, limits.maxPhotoSizeBytes());
        assertEquals(List.of("image/jpeg"), limits.allowedPhotoContentTypes());

        exportProperties.setMaxRows(250);
        assertEquals(250, metaService.getMeta().limits().maxExportRows());
    }

    @Test
    void thePagingLimitsAreTheOnesTheListsEnforce() {
        MetaResponse.Limits limits = metaService.getMeta().limits();

        assertEquals(VehicleService.MAX_PAGE_SIZE, limits.maxPageSize());
        assertEquals(10, limits.defaultPageSize());
    }
}
