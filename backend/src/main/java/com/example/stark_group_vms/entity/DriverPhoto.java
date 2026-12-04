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
 * A driver's photo, in a table of its own and sharing the driver's id, so a
 * driver has at most one. Separate from the {@code drivers} table for the same
 * reason as {@link VehiclePhoto}.
 */
@Getter
@Setter
@NoArgsConstructor
@Entity
@Table(name = "driver_photos")
public class DriverPhoto {

    @Id
    private Long id;

    @MapsId
    @OneToOne(fetch = FetchType.LAZY, optional = false)
    @JoinColumn(name = "id")
    private Driver driver;

    /** Needed to serve the bytes back under the right type. */
    @Column(nullable = false)
    private String contentType;

    /** Not {@code @Lob}, for the reason set out in {@link VehicleDocumentFile}. */
    @Column(nullable = false)
    private byte[] content;
}
