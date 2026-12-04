package com.example.stark_group_vms.service;

import com.example.stark_group_vms.config.PhotoProperties;
import com.example.stark_group_vms.dto.PhotoDownload;
import com.example.stark_group_vms.dto.PhotoResponse;
import com.example.stark_group_vms.entity.Driver;
import com.example.stark_group_vms.entity.DriverPhoto;
import com.example.stark_group_vms.entity.Vehicle;
import com.example.stark_group_vms.entity.VehiclePhoto;
import com.example.stark_group_vms.exception.ResourceNotFoundException;
import com.example.stark_group_vms.repository.DriverPhotoRepository;
import com.example.stark_group_vms.repository.DriverRepository;
import com.example.stark_group_vms.repository.VehiclePhotoRepository;
import com.example.stark_group_vms.repository.VehicleRepository;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.mockito.ArgumentCaptor;
import org.springframework.mock.web.MockMultipartFile;
import org.springframework.util.unit.DataSize;
import org.springframework.web.multipart.MultipartFile;

import java.nio.charset.StandardCharsets;
import java.time.LocalDateTime;
import java.util.Optional;

import static org.junit.jupiter.api.Assertions.assertArrayEquals;
import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertNotNull;
import static org.junit.jupiter.api.Assertions.assertNull;
import static org.junit.jupiter.api.Assertions.assertSame;
import static org.junit.jupiter.api.Assertions.assertThrows;
import static org.junit.jupiter.api.Assertions.assertTrue;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.anyLong;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.never;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;

/**
 * What the controller cannot see: which file is accepted, that a second upload
 * replaces the first rather than adding to it, and that the owner's
 * {@code photoUpdatedAt} and the stored bytes never disagree.
 */
class PhotoServiceTest {

    private VehicleRepository vehicleRepository;
    private VehiclePhotoRepository vehiclePhotoRepository;
    private DriverRepository driverRepository;
    private DriverPhotoRepository driverPhotoRepository;
    private PhotoProperties photoProperties;
    private PhotoService service;

    private Vehicle vehicle;
    private Driver driver;

    @BeforeEach
    void setUp() {
        vehicleRepository = mock(VehicleRepository.class);
        vehiclePhotoRepository = mock(VehiclePhotoRepository.class);
        driverRepository = mock(DriverRepository.class);
        driverPhotoRepository = mock(DriverPhotoRepository.class);
        photoProperties = new PhotoProperties();
        service = new PhotoService(vehicleRepository, vehiclePhotoRepository,
                driverRepository, driverPhotoRepository, photoProperties);

        vehicle = new Vehicle();
        vehicle.setId(1L);
        vehicle.setVehicleNumber("DHA-METRO-GA-12-3456");
        driver = new Driver();
        driver.setId(2L);
        driver.setFullName("Rahim Uddin");

        when(vehicleRepository.findById(1L)).thenReturn(Optional.of(vehicle));
        when(driverRepository.findById(2L)).thenReturn(Optional.of(driver));
        when(vehicleRepository.save(any(Vehicle.class)))
                .thenAnswer(invocation -> invocation.getArgument(0));
        when(driverRepository.save(any(Driver.class)))
                .thenAnswer(invocation -> invocation.getArgument(0));
    }

    private MultipartFile jpeg(String content) {
        return new MockMultipartFile("file", "front.jpg", "image/jpeg",
                content.getBytes(StandardCharsets.UTF_8));
    }

    @Test
    void savingAVehiclePhotoStoresTheBytesAndStampsTheVehicle() {
        PhotoResponse response = service.saveVehiclePhoto(1L, jpeg("a photo"));

        ArgumentCaptor<VehiclePhoto> captor = ArgumentCaptor.forClass(VehiclePhoto.class);
        verify(vehiclePhotoRepository).save(captor.capture());
        VehiclePhoto stored = captor.getValue();
        assertSame(vehicle, stored.getVehicle());
        assertEquals("image/jpeg", stored.getContentType());
        assertArrayEquals("a photo".getBytes(StandardCharsets.UTF_8), stored.getContent());

        // The stamp is what tells every list that a photo exists, so it is written
        // in the same transaction as the bytes.
        assertNotNull(vehicle.getPhotoUpdatedAt());
        assertEquals(1L, response.id());
        assertEquals(7L, response.sizeBytes());
        assertEquals(vehicle.getPhotoUpdatedAt(), response.photoUpdatedAt());
    }

    /**
     * A {@code timestamp(6)} column keeps microseconds, so a stamp with finer
     * digits would come back from the database as a different value than the one
     * the upload reported - and the client's cache-busting comparison would never
     * match.
     */
    @Test
    void theStampIsNoFinerThanTheColumnThatStoresIt() {
        service.saveVehiclePhoto(1L, jpeg("a photo"));

        assertEquals(0, vehicle.getPhotoUpdatedAt().getNano() % 1_000);
    }

    /**
     * The photo row shares the owner's id, so a second upload has to overwrite the
     * existing row. Inserting a new one would collide on the primary key.
     */
    @Test
    void uploadingAgainReplacesTheExistingPhotoRatherThanAddingOne() {
        VehiclePhoto existing = new VehiclePhoto();
        existing.setVehicle(vehicle);
        existing.setContentType("image/png");
        existing.setContent("old".getBytes(StandardCharsets.UTF_8));
        when(vehiclePhotoRepository.findById(1L)).thenReturn(Optional.of(existing));

        service.saveVehiclePhoto(1L, jpeg("new"));

        ArgumentCaptor<VehiclePhoto> captor = ArgumentCaptor.forClass(VehiclePhoto.class);
        verify(vehiclePhotoRepository).save(captor.capture());
        assertSame(existing, captor.getValue());
        assertEquals("image/jpeg", captor.getValue().getContentType());
        assertArrayEquals("new".getBytes(StandardCharsets.UTF_8), captor.getValue().getContent());
    }

    @Test
    void aPhotoIsServedWithTheTypeItWasStoredUnder() {
        VehiclePhoto stored = new VehiclePhoto();
        stored.setVehicle(vehicle);
        stored.setContentType("image/png");
        stored.setContent("bytes".getBytes(StandardCharsets.UTF_8));
        when(vehiclePhotoRepository.findById(1L)).thenReturn(Optional.of(stored));

        PhotoDownload download = service.getVehiclePhoto(1L);

        assertEquals("image/png", download.contentType());
        assertArrayEquals("bytes".getBytes(StandardCharsets.UTF_8), download.content());
    }

    @Test
    void readingAPhotoThatWasNeverUploadedIsNotFound() {
        when(vehiclePhotoRepository.findById(1L)).thenReturn(Optional.empty());

        assertEquals("Vehicle 1 has no photo",
                assertThrows(ResourceNotFoundException.class,
                        () -> service.getVehiclePhoto(1L)).getMessage());
    }

    @Test
    void readingThePhotoOfAVehicleThatDoesNotExistSaysSoAboutTheVehicle() {
        when(vehicleRepository.findById(9L)).thenReturn(Optional.empty());

        assertEquals("Vehicle not found with id: 9",
                assertThrows(ResourceNotFoundException.class,
                        () -> service.getVehiclePhoto(9L)).getMessage());
    }

    @Test
    void deletingAPhotoClearsBothTheRowAndTheStamp() {
        vehicle.setPhotoUpdatedAt(LocalDateTime.now());

        service.deleteVehiclePhoto(1L);

        verify(vehiclePhotoRepository).deleteById(1L);
        assertNull(vehicle.getPhotoUpdatedAt());
        verify(vehicleRepository).save(vehicle);
    }

    /** Deleting what is not there is a 404, not a silent success. */
    @Test
    void deletingAPhotoThatIsNotThereIsNotFound() {
        assertThrows(ResourceNotFoundException.class, () -> service.deleteVehiclePhoto(1L));
        verify(vehiclePhotoRepository, never()).deleteById(anyLong());
    }

    /**
     * The cascade helper is used while a vehicle is being deleted, where asking
     * first would be a wasted query and a missing photo is not an error.
     */
    @Test
    void theCascadeHelperIsSilentWhenThereIsNoPhoto() {
        service.deleteVehiclePhotoIfPresent(1L);

        verify(vehiclePhotoRepository).deleteById(1L);
        verify(vehicleRepository, never()).save(any(Vehicle.class));
    }

    @Test
    void aDocumentFileIsNotAPhoto() {
        MultipartFile pdf = new MockMultipartFile("file", "scan.pdf", "application/pdf",
                "%PDF".getBytes(StandardCharsets.UTF_8));

        String message = assertThrows(IllegalArgumentException.class,
                () -> service.saveVehiclePhoto(1L, pdf)).getMessage();

        assertTrue(message.contains("application/pdf"), message);
        assertTrue(message.contains("image/jpeg"), message);
        verify(vehiclePhotoRepository, never()).save(any(VehiclePhoto.class));
    }

    @Test
    void anEmptyUploadIsRefused() {
        MultipartFile empty = new MockMultipartFile("file", "front.jpg", "image/jpeg",
                new byte[0]);

        assertEquals("A photo file is required",
                assertThrows(IllegalArgumentException.class,
                        () -> service.saveVehiclePhoto(1L, empty)).getMessage());
    }

    @Test
    void aPhotoOverTheLimitIsRefusedBeforeItIsStored() {
        photoProperties.setMaxFileSize(DataSize.ofBytes(4));

        String message = assertThrows(IllegalArgumentException.class,
                () -> service.saveVehiclePhoto(1L, jpeg("more than four bytes"))).getMessage();

        assertTrue(message.contains("larger than"), message);
        verify(vehiclePhotoRepository, never()).save(any(VehiclePhoto.class));
    }

    /**
     * A driver photo goes through the same validation as a vehicle photo. If this
     * ever stops being true, the two endpoints have come to accept different files.
     */
    @Test
    void aDriverPhotoIsStoredAndValidatedTheSameWay() {
        PhotoResponse response = service.saveDriverPhoto(2L, jpeg("face"));

        ArgumentCaptor<DriverPhoto> captor = ArgumentCaptor.forClass(DriverPhoto.class);
        verify(driverPhotoRepository).save(captor.capture());
        assertSame(driver, captor.getValue().getDriver());
        assertEquals(2L, response.id());
        assertNotNull(driver.getPhotoUpdatedAt());

        MultipartFile pdf = new MockMultipartFile("file", "scan.pdf", "application/pdf",
                "%PDF".getBytes(StandardCharsets.UTF_8));
        assertThrows(IllegalArgumentException.class, () -> service.saveDriverPhoto(2L, pdf));
    }

    @Test
    void deletingADriverPhotoClearsBothTheRowAndTheStamp() {
        driver.setPhotoUpdatedAt(LocalDateTime.now());

        service.deleteDriverPhoto(2L);

        verify(driverPhotoRepository).deleteById(2L);
        assertNull(driver.getPhotoUpdatedAt());
    }

    @Test
    void readingTheDriverPhotoThatIsNotThereIsNotFound() {
        when(driverPhotoRepository.findById(2L)).thenReturn(Optional.empty());

        assertEquals("Driver 2 has no photo",
                assertThrows(ResourceNotFoundException.class,
                        () -> service.getDriverPhoto(2L)).getMessage());
    }
}
