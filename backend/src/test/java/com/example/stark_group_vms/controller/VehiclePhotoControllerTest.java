package com.example.stark_group_vms.controller;

import com.example.stark_group_vms.dto.PhotoDownload;
import com.example.stark_group_vms.dto.PhotoResponse;
import com.example.stark_group_vms.exception.GlobalExceptionHandler;
import com.example.stark_group_vms.exception.ResourceNotFoundException;
import com.example.stark_group_vms.service.PhotoService;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.http.HttpHeaders;
import org.springframework.mock.web.MockMultipartFile;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.request.MockMvcRequestBuilders;
import org.springframework.test.web.servlet.setup.MockMvcBuilders;

import java.nio.charset.StandardCharsets;
import java.time.LocalDateTime;

import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.Mockito.doNothing;
import static org.mockito.Mockito.doThrow;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.delete;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.content;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.header;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

class VehiclePhotoControllerTest {

    private MockMvc mockMvc;
    private PhotoService photoService;

    @BeforeEach
    void setUp() {
        photoService = mock(PhotoService.class);
        mockMvc = MockMvcBuilders.standaloneSetup(new VehiclePhotoController(photoService))
                .setControllerAdvice(new GlobalExceptionHandler())
                .build();
    }

    private MockMultipartFile jpeg() {
        return new MockMultipartFile("file", "front.jpg", "image/jpeg",
                "a photo".getBytes(StandardCharsets.UTF_8));
    }

    @Test
    void savePhoto_returnsWhatTheClientNeedsToRefreshItsOwnCopy() throws Exception {
        LocalDateTime stamp = LocalDateTime.of(2026, 12, 5, 10, 0);
        when(photoService.saveVehiclePhoto(eq(1L), any()))
                .thenReturn(new PhotoResponse(1L, "image/jpeg", 7L, stamp));

        mockMvc.perform(MockMvcRequestBuilders.multipart("/api/vehicles/1/photo")
                        .file(jpeg())
                        .with(request -> {
                            request.setMethod("PUT");
                            return request;
                        }))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.id").value(1))
                .andExpect(jsonPath("$.contentType").value("image/jpeg"))
                .andExpect(jsonPath("$.sizeBytes").value(7))
                .andExpect(jsonPath("$.photoUpdatedAt").value("2026-12-05T10:00:00"));
    }

    /**
     * A photo is rendered, not downloaded, so it is served inline and under its
     * own type - and marked no-cache, or a replacement would keep showing the
     * picture it replaced at the same unchanged address.
     */
    @Test
    void getPhoto_servesTheBytesInlineAndUncached() throws Exception {
        when(photoService.getVehiclePhoto(1L)).thenReturn(
                new PhotoDownload("image/png", "bytes".getBytes(StandardCharsets.UTF_8)));

        mockMvc.perform(get("/api/vehicles/1/photo"))
                .andExpect(status().isOk())
                .andExpect(header().string(HttpHeaders.CONTENT_TYPE, "image/png"))
                .andExpect(header().string(HttpHeaders.CONTENT_DISPOSITION, "inline"))
                .andExpect(header().string(HttpHeaders.CACHE_CONTROL, "no-cache, private"))
                .andExpect(header().longValue(HttpHeaders.CONTENT_LENGTH, 5))
                .andExpect(content().bytes("bytes".getBytes(StandardCharsets.UTF_8)));
    }

    @Test
    void getPhoto_whenThereIsNone_is404WithTheDocumentedEnvelope() throws Exception {
        when(photoService.getVehiclePhoto(1L))
                .thenThrow(new ResourceNotFoundException("Vehicle 1 has no photo"));

        mockMvc.perform(get("/api/vehicles/1/photo"))
                .andExpect(status().isNotFound())
                .andExpect(jsonPath("$.status").value(404))
                .andExpect(jsonPath("$.message").value("Vehicle 1 has no photo"));
    }

    @Test
    void deletePhoto_returns204() throws Exception {
        doNothing().when(photoService).deleteVehiclePhoto(1L);

        mockMvc.perform(delete("/api/vehicles/1/photo"))
                .andExpect(status().isNoContent());

        verify(photoService).deleteVehiclePhoto(1L);
    }

    @Test
    void deletePhoto_whenThereIsNone_is404() throws Exception {
        doThrow(new ResourceNotFoundException("Vehicle 1 has no photo"))
                .when(photoService).deleteVehiclePhoto(1L);

        mockMvc.perform(delete("/api/vehicles/1/photo"))
                .andExpect(status().isNotFound());
    }

    /** There is no collection to post to: one vehicle, one photo, replaced by PUT. */
    @Test
    void postIsNotAllowed() throws Exception {
        mockMvc.perform(post("/api/vehicles/1/photo"))
                .andExpect(status().isMethodNotAllowed());
    }

    @Test
    void savePhoto_whenTheFileIsRefused_is400() throws Exception {
        when(photoService.saveVehiclePhoto(eq(1L), any()))
                .thenThrow(new IllegalArgumentException(
                        "Unsupported photo type 'application/pdf'. Allowed values: image/jpeg"));

        mockMvc.perform(MockMvcRequestBuilders.multipart("/api/vehicles/1/photo")
                        .file(new MockMultipartFile("file", "scan.pdf", "application/pdf",
                                "%PDF".getBytes(StandardCharsets.UTF_8)))
                        .with(request -> {
                            request.setMethod("PUT");
                            return request;
                        }))
                .andExpect(status().isBadRequest())
                .andExpect(jsonPath("$.status").value(400))
                .andExpect(jsonPath("$.message").value(
                        "Unsupported photo type 'application/pdf'. Allowed values: image/jpeg"));
    }
}
