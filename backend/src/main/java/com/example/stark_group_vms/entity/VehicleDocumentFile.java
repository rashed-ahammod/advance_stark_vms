package com.example.stark_group_vms.entity;

import jakarta.persistence.Column;
import jakarta.persistence.Entity;
import jakarta.persistence.FetchType;
import jakarta.persistence.Id;
import jakarta.persistence.JoinColumn;
import jakarta.persistence.MapsId;
import jakarta.persistence.OneToOne;
import jakarta.persistence.Table;
import lombok.Getter;
import lombok.NoArgsConstructor;
import lombok.Setter;

/**
 * The bytes of a document, in a table of their own and sharing the document's id.
 *
 * <p>Kept separate on purpose. A {@code byte[]} field declared lazy on the
 * document itself is still loaded eagerly unless the build runs Hibernate's
 * bytecode enhancer, so every listing would read every file. A second table makes
 * the cheap case cheap without relying on that.
 */
@Getter
@Setter
@NoArgsConstructor
@Entity
@Table(name = "vehicle_document_files")
public class VehicleDocumentFile {

    @Id
    private Long id;

    @MapsId
    @OneToOne(fetch = FetchType.LAZY, optional = false)
    @JoinColumn(name = "id")
    private VehicleDocument document;

    /**
     * Deliberately not annotated {@code @Lob}. On PostgreSQL that maps a byte array
     * to an {@code oid} large object stored outside the table, and deleting the row
     * leaves the object behind in {@code pg_largeobject} until someone runs
     * {@code vacuumlo} - a storage leak with no visible symptom. A plain byte array
     * maps to {@code bytea}, which is deleted with its row.
     */
    @Column(nullable = false)
    private byte[] content;
}
