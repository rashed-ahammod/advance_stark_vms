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

/** A driver's photo, handled exactly as {@link VehiclePhotoController} handles a vehicle's. */
@RestController
@RequestMapping("/api/drivers/{driverId}/photo")
public class DriverPhotoController {

    private final PhotoService photoService;

    public DriverPhotoController(PhotoService photoService) {
        this.photoService = photoService;
    }

    @PutMapping(consumes = MediaType.MULTIPART_FORM_DATA_VALUE)
    public ResponseEntity<PhotoResponse> savePhoto(
            @PathVariable Long driverId,
            @RequestPart("file") MultipartFile file) {
        return ResponseEntity.ok(photoService.saveDriverPhoto(driverId, file));
    }

    @GetMapping
    public ResponseEntity<byte[]> getPhoto(@PathVariable Long driverId) {
        PhotoDownload photo = photoService.getDriverPhoto(driverId);
        return ResponseEntity.ok()
                .header(HttpHeaders.CONTENT_DISPOSITION,
                        ContentDisposition.inline().build().toString())
                .cacheControl(CacheControl.noCache().cachePrivate())
                .contentType(MediaType.parseMediaType(photo.contentType()))
                .contentLength(photo.content().length)
                .body(photo.content());
    }

    @DeleteMapping
    public ResponseEntity<Void> deletePhoto(@PathVariable Long driverId) {
        photoService.deleteDriverPhoto(driverId);
        return ResponseEntity.noContent().build();
    }
}
