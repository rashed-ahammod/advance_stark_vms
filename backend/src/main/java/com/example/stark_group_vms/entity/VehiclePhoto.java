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
 * A vehicle's photo, in a table of its own and sharing the vehicle's id, so a
 * vehicle has at most one.
 *
 * <p>Kept out of the {@code vehicles} table for the reason given in
 * {@link VehicleDocumentFile}: a {@code byte[]} on the entity is loaded eagerly
 * unless the build runs Hibernate's bytecode enhancer, so every page of the
 * vehicle list would carry every photo. A second table makes the cheap case
 * cheap without relying on that.
 */
@Getter
@Setter
@NoArgsConstructor
@Entity
@Table(name = "vehicle_photos")
public class VehiclePhoto {

    @Id
    private Long id;

    @MapsId
    @OneToOne(fetch = FetchType.LAZY, optional = false)
    @JoinColumn(name = "id")
    private Vehicle vehicle;

    /** Needed to serve the bytes back under the right type. */
    @Column(nullable = false)
    private String contentType;

    /** Not {@code @Lob}, for the reason set out in {@link VehicleDocumentFile}. */
    @Column(nullable = false)
    private byte[] content;
}
