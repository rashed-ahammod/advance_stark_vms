package com.example.stark_group_vms.controller;

import com.example.stark_group_vms.dto.AssignmentFilter;
import com.example.stark_group_vms.dto.DriverAssignmentResponse;
import com.example.stark_group_vms.exception.GlobalExceptionHandler;
import com.example.stark_group_vms.service.AssignmentService;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.mockito.ArgumentCaptor;
import org.springframework.data.domain.Page;
import org.springframework.data.domain.PageImpl;
import org.springframework.data.domain.PageRequest;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.setup.MockMvcBuilders;

import java.time.LocalDate;
import java.time.LocalDateTime;
import java.util.List;

import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.ArgumentMatchers.isNull;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.when;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

class AssignmentControllerTest {

    private MockMvc mockMvc;
    private AssignmentService assignmentService;

    @BeforeEach
    void setUp() {
        assignmentService = mock(AssignmentService.class);
        mockMvc = MockMvcBuilders.standaloneSetup(new AssignmentController(assignmentService))
                .setControllerAdvice(new GlobalExceptionHandler())
                .build();
    }

    private DriverAssignmentResponse openSpell() {
        return new DriverAssignmentResponse(9L, 1L, "DHA-METRO-GA-12-3456", 5L,
                "Rahim Uddin", LocalDateTime.of(2026, 11, 20, 9, 0), null, true, 15);
    }

    /** A spell whose driver record has since been deleted. */
    private DriverAssignmentResponse closedSpellOfADeletedDriver() {
        return new DriverAssignmentResponse(8L, 1L, "DHA-METRO-GA-12-3456", null,
                "Karim Mia", LocalDateTime.of(2026, 9, 1, 9, 0),
                LocalDateTime.of(2026, 11, 20, 9, 0), false, 80);
    }

    @Test
    void getAssignments_returnsPagedResponseJson() throws Exception {
        Page<DriverAssignmentResponse> page = new PageImpl<>(
                List.of(openSpell(), closedSpellOfADeletedDriver()), PageRequest.of(0, 10), 2);
        when(assignmentService.getAssignments(eq(0), eq(10), isNull(), isNull(),
                any(AssignmentFilter.class))).thenReturn(page);

        mockMvc.perform(get("/api/assignments"))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.totalElements").value(2))
                .andExpect(jsonPath("$.content[0].id").value(9))
                .andExpect(jsonPath("$.content[0].vehicleNumber").value("DHA-METRO-GA-12-3456"))
                .andExpect(jsonPath("$.content[0].driverId").value(5))
                .andExpect(jsonPath("$.content[0].active").value(true))
                .andExpect(jsonPath("$.content[0].releasedAt").doesNotExist())
                .andExpect(jsonPath("$.content[0].days").value(15))
                // The deleted driver's spell keeps the recorded name and loses the id.
                .andExpect(jsonPath("$.content[1].driverId").doesNotExist())
                .andExpect(jsonPath("$.content[1].driverName").value("Karim Mia"))
                .andExpect(jsonPath("$.content[1].active").value(false));
    }

    @Test
    void getAssignments_passesEveryFilterToTheService() throws Exception {
        Page<DriverAssignmentResponse> page = new PageImpl<>(List.of(), PageRequest.of(0, 10), 0);
        ArgumentCaptor<AssignmentFilter> filter = ArgumentCaptor.forClass(AssignmentFilter.class);
        when(assignmentService.getAssignments(eq(0), eq(10), eq("assignedAt"), eq("asc"),
                filter.capture())).thenReturn(page);

        mockMvc.perform(get("/api/assignments")
                        .param("search", "rahim")
                        .param("vehicleId", "1")
                        .param("driverId", "5")
                        .param("active", "true")
                        .param("from", "2026-01-01")
                        .param("to", "2026-12-31")
                        .param("sortBy", "assignedAt")
                        .param("sortDir", "asc"))
                .andExpect(status().isOk());

        AssignmentFilter captured = filter.getValue();
        org.junit.jupiter.api.Assertions.assertEquals("rahim", captured.search());
        org.junit.jupiter.api.Assertions.assertEquals(1L, captured.vehicleId());
        org.junit.jupiter.api.Assertions.assertEquals(5L, captured.driverId());
        org.junit.jupiter.api.Assertions.assertEquals(Boolean.TRUE, captured.active());
        org.junit.jupiter.api.Assertions.assertEquals(LocalDate.of(2026, 1, 1), captured.from());
        org.junit.jupiter.api.Assertions.assertEquals(LocalDate.of(2026, 12, 31), captured.to());
    }

    /** Absent must stay null: false would narrow to the finished spells. */
    @Test
    void getAssignments_withoutTheActiveParameter_leavesItNull() throws Exception {
        Page<DriverAssignmentResponse> page = new PageImpl<>(List.of(), PageRequest.of(0, 10), 0);
        ArgumentCaptor<AssignmentFilter> filter = ArgumentCaptor.forClass(AssignmentFilter.class);
        when(assignmentService.getAssignments(eq(0), eq(10), isNull(), isNull(),
                filter.capture())).thenReturn(page);

        mockMvc.perform(get("/api/assignments")).andExpect(status().isOk());

        org.junit.jupiter.api.Assertions.assertNull(filter.getValue().active());
        org.junit.jupiter.api.Assertions.assertNull(filter.getValue().vehicleId());
    }

    @Test
    void getAssignments_unknownSortField_returns400() throws Exception {
        when(assignmentService.getAssignments(eq(0), eq(10), eq("password"), any(),
                any(AssignmentFilter.class)))
                .thenThrow(new IllegalArgumentException(
                        "Cannot sort by 'password'. Allowed values: assignedAt, id"));

        mockMvc.perform(get("/api/assignments").param("sortBy", "password"))
                .andExpect(status().isBadRequest())
                .andExpect(jsonPath("$.message", org.hamcrest.Matchers.containsString(
                        "Cannot sort by 'password'")));
    }

    @Test
    void getAssignments_unparseableDate_returns400() throws Exception {
        mockMvc.perform(get("/api/assignments").param("from", "yesterday"))
                .andExpect(status().isBadRequest());
    }
}
