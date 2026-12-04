package com.example.stark_group_vms.controller;

import com.example.stark_group_vms.dto.CsvExport;
import com.example.stark_group_vms.dto.VehicleFilter;
import com.example.stark_group_vms.enums.VehicleStatus;
import com.example.stark_group_vms.exception.GlobalExceptionHandler;
import com.example.stark_group_vms.service.ExportService;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.mockito.ArgumentCaptor;
import org.springframework.http.HttpHeaders;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.setup.MockMvcBuilders;

import java.nio.charset.StandardCharsets;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.content;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.header;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

class ExportControllerTest {

    private MockMvc mockMvc;
    private ExportService exportService;

    @BeforeEach
    void setUp() {
        exportService = mock(ExportService.class);
        mockMvc = MockMvcBuilders.standaloneSetup(new ExportController(exportService))
                .setControllerAdvice(new GlobalExceptionHandler())
                .build();
    }

    private CsvExport sample() {
        return new CsvExport("vehicles-2026-12-05.csv",
                "id,vehicleNumber\r\n1,DHA-METRO-GA-12-3456\r\n".getBytes(StandardCharsets.UTF_8));
    }

    @Test
    void exportVehicles_servesTheFileAsADownload() throws Exception {
        when(exportService.exportVehicles(any(), any(), any(VehicleFilter.class)))
                .thenReturn(sample());

        mockMvc.perform(get("/api/export/vehicles"))
                .andExpect(status().isOk())
                .andExpect(header().string(HttpHeaders.CONTENT_TYPE, "text/csv;charset=UTF-8"))
                .andExpect(header().string(HttpHeaders.CONTENT_DISPOSITION,
                        "attachment; filename=\"vehicles-2026-12-05.csv\"; "
                                + "filename*=UTF-8''vehicles-2026-12-05.csv"))
                .andExpect(content().string("id,vehicleNumber\r\n1,DHA-METRO-GA-12-3456\r\n"));
    }

    /** The export takes the list's own filters, so the file matches the screen. */
    @Test
    void exportVehicles_passesTheListsFiltersAndSortThrough() throws Exception {
        when(exportService.exportVehicles(any(), any(), any(VehicleFilter.class)))
                .thenReturn(sample());

        mockMvc.perform(get("/api/export/vehicles")
                        .param("search", "toyota")
                        .param("status", "AVAILABLE")
                        .param("assigned", "true")
                        .param("sortBy", "brand")
                        .param("sortDir", "asc"))
                .andExpect(status().isOk());

        ArgumentCaptor<VehicleFilter> filter = ArgumentCaptor.forClass(VehicleFilter.class);
        verify(exportService).exportVehicles(eq("brand"), eq("asc"), filter.capture());
        assertEquals("toyota", filter.getValue().search());
        assertEquals(VehicleStatus.AVAILABLE, filter.getValue().status());
        assertEquals(Boolean.TRUE, filter.getValue().assigned());
    }

    /** Too large an export is a refusal in the documented envelope, not a part file. */
    @Test
    void anExportOverTheLimitIs400WithTheRowCount() throws Exception {
        when(exportService.exportVehicles(any(), any(), any(VehicleFilter.class)))
                .thenThrow(new IllegalArgumentException("This export would contain 42000 rows, "
                        + "which is more than the limit of 10000. Narrow it with the filters "
                        + "and try again"));

        mockMvc.perform(get("/api/export/vehicles"))
                .andExpect(status().isBadRequest())
                .andExpect(jsonPath("$.status").value(400))
                .andExpect(jsonPath("$.message").value(
                        org.hamcrest.Matchers.containsString("42000 rows")));
    }

    @Test
    void anUnknownFilterValueIs400() throws Exception {
        mockMvc.perform(get("/api/export/vehicles").param("status", "SOLD"))
                .andExpect(status().isBadRequest());
    }

    @Test
    void everyListHasAnExportPath() throws Exception {
        when(exportService.exportDrivers(any(), any(), any())).thenReturn(sample());
        when(exportService.exportDocuments(any(), any(), any())).thenReturn(sample());
        when(exportService.exportMaintenance(any(), any(), any())).thenReturn(sample());
        when(exportService.exportAssignments(any(), any(), any())).thenReturn(sample());

        for (String path : new String[]{"drivers", "documents", "maintenance", "assignments"}) {
            mockMvc.perform(get("/api/export/" + path)).andExpect(status().isOk());
        }
    }

    /** Exports are reads. */
    @Test
    void anExportCannotBePosted() throws Exception {
        mockMvc.perform(post("/api/export/vehicles"))
                .andExpect(status().isMethodNotAllowed());
    }
}
