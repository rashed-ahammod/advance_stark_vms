package com.example.stark_group_vms.config;

import org.springframework.boot.context.properties.ConfigurationProperties;
import org.springframework.stereotype.Component;
import org.springframework.util.unit.DataSize;

import java.util.List;

/**
 * Limits on uploaded vehicle documents. Bound the same way as
 * {@code SecurityProperties} rather than scattered {@code @Value} annotations.
 */
@Component
@ConfigurationProperties(prefix = "app.storage")
public class StorageProperties {

    /** Largest single document accepted. Files live in the database, so this is deliberately small. */
    private DataSize maxFileSize = DataSize.ofMegabytes(5);

    /** Only these are accepted; anything else is refused before a byte is stored. */
    private List<String> allowedContentTypes =
            List.of("application/pdf", "image/jpeg", "image/png");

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
