package com.example.stark_group_vms.service;

import com.example.stark_group_vms.config.DocumentProperties;
import com.example.stark_group_vms.config.StorageProperties;
import com.example.stark_group_vms.dto.DocumentDownload;
import com.example.stark_group_vms.dto.DocumentFilter;
import com.example.stark_group_vms.dto.VehicleDocumentResponse;
import com.example.stark_group_vms.entity.Vehicle;
import com.example.stark_group_vms.entity.VehicleDocument;
import com.example.stark_group_vms.entity.VehicleDocumentFile;
import com.example.stark_group_vms.exception.ResourceInUseException;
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

    public static final int MAX_PAGE_SIZE = 100;

    /** Soonest to lapse first, which is the order this list exists to produce. */
    public static final String DEFAULT_SORT_BY = "expiryDate";
    public static final String DEFAULT_SORT_DIR = "asc";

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
    public Page<VehicleDocumentResponse> getDocuments(Long vehicleId, int page, int size,
                                                      boolean archived) {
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
        // The current papers, unless the archive was asked for. A replaced paper is
        // history: showing it beside the live one is how an expired document ends up
        // looking like a problem long after it was dealt with.
        Page<VehicleDocument> documents = archived
                ? documentRepository.findByVehicleIdAndSupersededByIsNotNull(vehicleId, pageable)
                : documentRepository.findByVehicleIdAndSupersededByIsNull(vehicleId, pageable);
        return documents.map(this::toResponse);
    }

    /** The fields a client may sort the fleet-wide list by. */
    public static final Set<String> SORTABLE_FIELDS = Set.of(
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

        return toResponse(store(vehicle, details, upload));
    }

    /**
     * Renews a paper: stores the new one and marks the old one as superseded by it,
     * in a single transaction, so there is never a moment where a vehicle has two
     * current insurance papers or none.
     *
     * <p>The new document inherits its {@code documentType} from the one it
     * replaces. A renewal is the same kind of paper by definition, and asking for
     * the type again would only let it be answered wrongly.
     */
    @Transactional
    public VehicleDocumentResponse renewDocument(Long vehicleId, Long documentId,
                                                 VehicleDocument details,
                                                 MultipartFile upload) {
        VehicleDocument existing = findEntity(vehicleId, documentId);
        if (existing.getSupersededBy() != null) {
            throw new ResourceInUseException("Document " + documentId
                    + " was already renewed by document " + existing.getSupersededBy().getId()
                    + "; renew that one instead");
        }

        details.setDocumentType(existing.getDocumentType());
        validateDates(details);
        validateUpload(upload);

        VehicleDocument renewal = store(existing.getVehicle(), details, upload);
        existing.setSupersededBy(renewal);
        documentRepository.save(existing);
        return toResponse(renewal);
    }

    private VehicleDocument store(Vehicle vehicle, VehicleDocument details,
                                  MultipartFile upload) {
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
        return saved;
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

        // Whatever this paper replaced becomes current again. Without this, deleting
        // a renewal would leave the vehicle with an archived paper and no current one
        // of that kind - worse than before the renewal, and invisible in every list.
        List<VehicleDocument> predecessors =
                documentRepository.findBySupersededById(existing.getId());
        predecessors.forEach(predecessor -> predecessor.setSupersededBy(null));
        if (!predecessors.isEmpty()) {
            documentRepository.saveAll(predecessors);
            // Flushed before the delete so the foreign key is already clear when it runs.
            documentRepository.flush();
        }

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
        List<VehicleDocument> documents = documentRepository
                .findByVehicleId(vehicleId, Pageable.unpaged())
                .getContent();
        if (documents.isEmpty()) {
            return;
        }

        // The documents reference each other through renewals, so those references
        // are cleared before the rows go, or the self foreign key refuses the delete.
        documents.forEach(document -> document.setSupersededBy(null));
        documentRepository.saveAll(documents);
        documentRepository.flush();

        fileRepository.deleteByIdIn(documents.stream().map(VehicleDocument::getId).toList());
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
