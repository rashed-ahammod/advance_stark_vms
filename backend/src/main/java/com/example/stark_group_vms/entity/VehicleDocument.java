package com.example.stark_group_vms.entity;

import com.example.stark_group_vms.enums.DocumentType;
import jakarta.persistence.*;
import jakarta.validation.constraints.NotNull;
import lombok.AccessLevel;
import lombok.Getter;
import lombok.NoArgsConstructor;
import lombok.Setter;
import org.hibernate.annotations.CreationTimestamp;
import org.hibernate.annotations.UpdateTimestamp;

import java.time.LocalDate;
import java.time.LocalDateTime;

/**
 * A paper belonging to a vehicle: its registration, tax token, insurance and so
 * on. This row holds only the description of the file; the bytes live in
 * {@link VehicleDocumentFile}, keyed by the same id, so listing a vehicle's
 * documents never drags the files through memory.
 */
@Getter
@Setter
@NoArgsConstructor
@Entity
@Table(name = "vehicle_documents")
public class VehicleDocument {

    @Id
    @GeneratedValue(strategy = GenerationType.IDENTITY)
    private Long id;

    @ManyToOne(fetch = FetchType.LAZY, optional = false)
    @JoinColumn(name = "vehicle_id", nullable = false)
    private Vehicle vehicle;

    @NotNull(message = "Document type is required")
    @Enumerated(EnumType.STRING)
    @Column(nullable = false)
    private DocumentType documentType;

    private String documentNumber;

    private LocalDate issueDate;

    /** When the paper stops being valid. Null for a document that never expires. */
    private LocalDate expiryDate;

    @Column(nullable = false)
    private String fileName;

    @Column(nullable = false)
    private String contentType;

    @Column(nullable = false)
    private Long fileSize;

    private String notes;

    /**
     * The document that replaced this one, set when it is renewed. Null means this
     * is the current paper of its kind.
     *
     * <p>A reference to the replacement rather than a plain archived flag: it says
     * which paper took over, so the chain of renewals can be walked, and nothing has
     * to be deleted to keep the fleet's counts honest. An expired insurance that was
     * renewed last week is history, not a problem, and this is what tells the two
     * apart.
     */
    @ManyToOne(fetch = FetchType.LAZY)
    @JoinColumn(name = "superseded_by_id")
    private VehicleDocument supersededBy;

    @Setter(AccessLevel.NONE)
    @CreationTimestamp
    @Column(updatable = false)
    private LocalDateTime uploadedAt;

    @Setter(AccessLevel.NONE)
    @UpdateTimestamp
    private LocalDateTime updatedAt;
}
