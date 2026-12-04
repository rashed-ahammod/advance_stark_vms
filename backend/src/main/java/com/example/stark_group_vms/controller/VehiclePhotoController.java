package com.example.stark_group_vms.controller;

import com.example.stark_group_vms.dto.PhotoDownload;
import com.example.stark_group_vms.dto.PhotoResponse;
import com.example.stark_group_vms.service.PhotoService;
import org.springframework.http.CacheControl;
import org.springframework.http.ContentDisposition;
import org.springframework.http.HttpHeaders;
import org.springframework.http.MediaType;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.DeleteMapping;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PutMapping;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RequestPart;
import org.springframework.web.bind.annotation.RestController;
import org.springframework.web.multipart.MultipartFile;

/**
 * A vehicle has one photo, so the path names it in the singular and there is no
 * id to address: {@code PUT} replaces whatever is there, {@code GET} serves it,
 * {@code DELETE} removes it.
 */
@RestController
@RequestMapping("/api/vehicles/{vehicleId}/photo")
public class VehiclePhotoController {

    private final PhotoService photoService;

    public VehiclePhotoController(PhotoService photoService) {
        this.photoService = photoService;
    }

    @PutMapping(consumes = MediaType.MULTIPART_FORM_DATA_VALUE)
    public ResponseEntity<PhotoResponse> savePhoto(
            @PathVariable Long vehicleId,
            @RequestPart("file") MultipartFile file) {
        return ResponseEntity.ok(photoService.saveVehiclePhoto(vehicleId, file));
    }

    /**
     * Served {@code inline} rather than as an attachment, because a photo is
     * rendered in an image view, not downloaded. {@code no-cache} means a client
     * may keep it but must check before reusing it, so a replaced photo is never
     * shown in place of the new one.
     */
    @GetMapping
    public ResponseEntity<byte[]> getPhoto(@PathVariable Long vehicleId) {
        PhotoDownload photo = photoService.getVehiclePhoto(vehicleId);
        return ResponseEntity.ok()
                .header(HttpHeaders.CONTENT_DISPOSITION,
                        ContentDisposition.inline().build().toString())
                .cacheControl(CacheControl.noCache().cachePrivate())
                .contentType(MediaType.parseMediaType(photo.contentType()))
                .contentLength(photo.content().length)
                .body(photo.content());
    }

    @DeleteMapping
    public ResponseEntity<Void> deletePhoto(@PathVariable Long vehicleId) {
        photoService.deleteVehiclePhoto(vehicleId);
        return ResponseEntity.noContent().build();
    }
}
