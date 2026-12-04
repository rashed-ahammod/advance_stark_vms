package com.example.stark_group_vms.config;

import org.springframework.boot.context.properties.ConfigurationProperties;
import org.springframework.stereotype.Component;
import org.springframework.util.unit.DataSize;

import java.util.List;

/**
 * Limits on vehicle and driver photos. Separate from {@code StorageProperties}
 * rather than shared with it: a document may be a PDF, a photo may not, and a
 * photo of a vehicle needs nowhere near the size a scanned paper does.
 */
@Component
@ConfigurationProperties(prefix = "app.photos")
public class PhotoProperties {

    /** Largest photo accepted. Photos live in the database, so this is small on purpose. */
    private DataSize maxFileSize = DataSize.ofMegabytes(2);

    /** Images only; anything else is refused before a byte is stored. */
    private List<String> allowedContentTypes =
            List.of("image/jpeg", "image/png", "image/webp");

    public DataSize getMaxFileSize() {
        return maxFileSize;
    }

    public void setMaxFileSize(DataSize maxFileSize) {
        this.maxFileSize = maxFileSize;
    }

    public List<String> getAllowedContentTypes() {
        return allowedContentTypes;
    }

    public void setAllowedContentTypes(List<String> allowedContentTypes) {
        this.allowedContentTypes = allowedContentTypes;
    }
}
