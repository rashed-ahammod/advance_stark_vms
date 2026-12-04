package com.example.stark_group_vms.service;

import com.example.stark_group_vms.config.DocumentProperties;
import com.example.stark_group_vms.config.StorageProperties;
import com.example.stark_group_vms.dto.DocumentDownload;
import com.example.stark_group_vms.dto.DocumentFilter;
import com.example.stark_group_vms.dto.VehicleDocumentResponse;
import com.example.stark_group_vms.entity.Vehicle;
import com.example.stark_group_vms.entity.VehicleDocument;
import com.example.stark_group_vms.entity.VehicleDocumentFile;
import com.example.stark_group_vms.exception.ResourceNotFoundException;
import com.example.stark_group_vms.repository.VehicleDocumentFileRepository;
import com.example.stark_group_vms.repository.VehicleDocumentRepository;
import com.example.stark_group_vms.repository.VehicleRepository;
import com.example.stark_group_vms.specification.DocumentSpecifications;
import org.springframework.data.domain.Page;
import org.springframework.data.domain.PageRequest;
import org.springframework.data.domain.Pageable;
import org.springframework.data.domain.Sort;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.web.multipart.MultipartFile;

import java.io.IOException;
import java.nio.file.Paths;
import java.time.LocalDate;
import java.util.List;
import java.util.Map;
import java.util.Set;
import java.util.stream.Collectors;

@Service
public class VehicleDocumentService {

    private static final int MAX_PAGE_SIZE = 100;

    private final VehicleDocumentRepository documentRepository;
    private final VehicleDocumentFileRepository fileRepository;
    private final VehicleRepository vehicleRepository;
    private final StorageProperties storageProperties;
    private final DocumentProperties documentProperties;

    public VehicleDocumentService(VehicleDocumentRepository documentRepository,
                                  VehicleDocumentFileRepository fileRepository,
                                  VehicleRepository vehicleRepository,
                                  StorageProperties storageProperties,
                                  DocumentProperties documentProperties) {
        this.documentRepository = documentRepository;
        this.fileRepository = fileRepository;
        this.vehicleRepository = vehicleRepository;
        this.storageProperties = storageProperties;
        this.documentProperties = documentProperties;
    }

    @Transactional(readOnly = true)
    public Page<VehicleDocumentResponse> getDocuments(Long vehicleId, int page, int size) {
        requireVehicle(vehicleId);
        if (page < 0) {
            throw new IllegalArgumentException("Page index must not be less than zero");
        }
        if (size < 1) {
            throw new IllegalArgumentException("Page size must not be less than one");
        }
        if (size > MAX_PAGE_SIZE) {
            throw new IllegalArgumentException(
                    "Page size must not be greater than " + MAX_PAGE_SIZE);
        }
        // Soonest expiry first, so the papers that need attention lead the list;
        // documents without an expiry date sort last.
        Pageable pageable = PageRequest.of(page, size,
                Sort.by(Sort.Order.asc("expiryDate").nullsLast(), Sort.Order.desc("id")));
        return documentRepository.findByVehicleId(vehicleId, pageable)
                .map(this::toResponse);
    }

    /** The fields a client may sort the fleet-wide list by. */
    private static final Set<String> SORTABLE_FIELDS = Set.of(
            "id", "documentType", "documentNumber", "issueDate", "expiryDate",
            "fileName", "fileSize", "vehicleNumber", "uploadedAt", "updatedAt");

    /** {@code vehicleNumber} lives on the vehicle, not on the document. */
    private static final Map<String, String> SORT_PATHS =
            Map.of("vehicleNumber", "vehicle.vehicleNumber");

    /**
     * Every document in the fleet, narrowed by the filter. This is what answers
     * "which papers are about to lapse" without walking the vehicles one by one.
     */
    @Transactional(readOnly = true)
    public Page<VehicleDocumentResponse> getAllDocuments(int page, int size, String sortBy,
                                                         String sortDir, DocumentFilter filter) {
        if (page < 0) {
            throw new IllegalArgumentException("Page index must not be less than zero");
        }
        if (size < 1) {
            throw new IllegalArgumentException("Page size must not be less than one");
        }
        if (size > MAX_PAGE_SIZE) {
            throw new IllegalArgumentException(
                    "Page size must not be greater than " + MAX_PAGE_SIZE);
        }

        LocalDate today = LocalDate.now();
        Pageable pageable = PageRequest.of(page, size, resolveSort(sortBy, sortDir));
        return documentRepository
                .findAll(DocumentSpecifications.matching(filter, today, warningDays()), pageable)
                .map(this::toResponse);
    }

    private Sort resolveSort(String sortBy, String sortDir) {
        if (sortBy == null || sortBy.isBlank()) {
            // Soonest to lapse first; papers without an expiry date come last.
            return Sort.by(Sort.Order.asc("expiryDate").nullsLast(), Sort.Order.desc("id"));
        }

        String field = sortBy.trim();
        if (!SORTABLE_FIELDS.contains(field)) {
            String allowed = SORTABLE_FIELDS.stream().sorted().collect(Collectors.joining(", "));
            throw new IllegalArgumentException(
                    "Cannot sort by '" + field + "'. Allowed values: " + allowed);
        }

        String direction = (sortDir == null || sortDir.isBlank()) ? "desc" : sortDir.trim();
        if (!direction.equalsIgnoreCase("asc") && !direction.equalsIgnoreCase("desc")) {
            throw new IllegalArgumentException(
                    "Invalid value '" + sortDir + "' for sortDir. Allowed values: asc, desc");
        }

        // NULLS LAST in both directions: an unknown value must never lead a sorted
        // list. PostgreSQL would otherwise put nulls first on a descending sort.
        return Sort.by(new Sort.Order(Sort.Direction.fromString(direction),
                SORT_PATHS.getOrDefault(field, field)).nullsLast());
    }

    private VehicleDocumentResponse toResponse(VehicleDocument document) {
        return VehicleDocumentResponse.from(document, LocalDate.now(), warningDays());
    }

    private int warningDays() {
        return documentProperties.getExpiryWarningDays();
    }

    @Transactional(readOnly = true)
    public VehicleDocumentResponse getDocument(Long vehicleId, Long documentId) {
        return toResponse(findEntity(vehicleId, documentId));
    }

    @Transactional(readOnly = true)
    public DocumentDownload download(Long vehicleId, Long documentId) {
        VehicleDocument document = findEntity(vehicleId, documentId);
        VehicleDocumentFile file = fileRepository.findById(documentId)
                .orElseThrow(() -> new ResourceNotFoundException(
                        "Document file not found with id: " + documentId));
        return new DocumentDownload(document.getFileName(), document.getContentType(),
                file.getContent());
    }

    @Transactional
    public VehicleDocumentResponse createDocument(Long vehicleId, VehicleDocument details,
                                                  MultipartFile upload) {
        Vehicle vehicle = requireVehicle(vehicleId);
        validateDates(details);
        validateUpload(upload);

        VehicleDocument document = new VehicleDocument();
        document.setVehicle(vehicle);
        copyMetadata(details, document);
        document.setFileName(cleanFileName(upload.getOriginalFilename()));
        document.setContentType(upload.getContentType());
        document.setFileSize(upload.getSize());
        VehicleDocument saved = documentRepository.save(document);

        VehicleDocumentFile file = new VehicleDocumentFile();
        file.setDocument(saved);
        file.setContent(readBytes(upload));
        fileRepository.save(file);

        return toResponse(saved);
    }

    /** Only the description is editable; replacing the file means deleting and re-uploading. */
    @Transactional
    public VehicleDocumentResponse updateDocument(Long vehicleId, Long documentId,
                                                  VehicleDocument details) {
        VehicleDocument existing = findEntity(vehicleId, documentId);
        validateDates(details);
        copyMetadata(details, existing);
        return toResponse(documentRepository.save(existing));
    }

    @Transactional
    public void deleteDocument(Long vehicleId, Long documentId) {
        VehicleDocument existing = findEntity(vehicleId, documentId);
        // The file row points at the document, so it has to go first.
        fileRepository.deleteById(existing.getId());
        documentRepository.delete(existing);
    }

    /**
     * Clears everything belonging to a vehicle that is being deleted. Without this
     * the foreign key would refuse the delete and the caller would see an
     * unexplained conflict.
     */
    @Transactional
    public void deleteAllForVehicle(Long vehicleId) {
        List<Long> documentIds = documentRepository
                .findByVehicleId(vehicleId, Pageable.unpaged())
                .map(VehicleDocument::getId)
                .getContent();
        if (documentIds.isEmpty()) {
            return;
        }
        fileRepository.deleteByIdIn(documentIds);
        documentRepository.deleteByVehicleId(vehicleId);
    }

    @Transactional(readOnly = true)
    public long countForVehicle(Long vehicleId) {
        return documentRepository.countByVehicleId(vehicleId);
    }

    private void copyMetadata(VehicleDocument from, VehicleDocument to) {
        to.setDocumentType(from.getDocumentType());
        to.setDocumentNumber(from.getDocumentNumber());
        to.setIssueDate(from.getIssueDate());
        to.setExpiryDate(from.getExpiryDate());
        to.setNotes(from.getNotes());
    }

    private void validateDates(VehicleDocument details) {
        if (details.getDocumentType() == null) {
            throw new IllegalArgumentException("Document type is required");
        }
        if (details.getIssueDate() != null && details.getExpiryDate() != null
                && details.getExpiryDate().isBefore(details.getIssueDate())) {
            throw new IllegalArgumentException("Expiry date must not be before the issue date");
        }
    }

    private void validateUpload(MultipartFile upload) {
        if (upload == null || upload.isEmpty()) {
            throw new IllegalArgumentException("A document file is required");
        }

        long maxBytes = storageProperties.getMaxFileSize().toBytes();
        if (upload.getSize() > maxBytes) {
            throw new IllegalArgumentException("File is larger than the "
                    + storageProperties.getMaxFileSize().toMegabytes() + " MB limit");
        }

        String contentType = upload.getContentType();
        List<String> allowed = storageProperties.getAllowedContentTypes();
        if (contentType == null || !allowed.contains(contentType.toLowerCase())) {
            throw new IllegalArgumentException("Unsupported file type '" + contentType
                    + "'. Allowed values: " + String.join(", ", allowed));
        }
    }

    /**
     * Keeps only the last path segment. A browser may send a full path, and some
     * clients send one chosen by the user, so the stored name must not be able to
     * carry directories.
     */
    private String cleanFileName(String originalName) {
        if (originalName == null || originalName.isBlank()) {
            return "document";
        }
        String name = Paths.get(originalName.replace('\\', '/')).getFileName().toString();
        return name.isBlank() ? "document" : name;
    }

    private byte[] readBytes(MultipartFile upload) {
        try {
            return upload.getBytes();
        } catch (IOException ex) {
            throw new IllegalStateException("Could not read the uploaded file", ex);
        }
    }

    private Vehicle requireVehicle(Long vehicleId) {
        return vehicleRepository.findById(vehicleId)
                .orElseThrow(() -> new ResourceNotFoundException(
                        "Vehicle not found with id: " + vehicleId));
    }

    private VehicleDocument findEntity(Long vehicleId, Long documentId) {
        requireVehicle(vehicleId);
        return documentRepository.findByIdAndVehicleId(documentId, vehicleId)
                .orElseThrow(() -> new ResourceNotFoundException(
                        "Document not found with id: " + documentId));
    }
}
