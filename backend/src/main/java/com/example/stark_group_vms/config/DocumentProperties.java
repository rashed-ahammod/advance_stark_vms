package com.example.stark_group_vms.config;

import org.springframework.boot.context.properties.ConfigurationProperties;
import org.springframework.stereotype.Component;

/**
 * How far ahead a document counts as expiring. Bound the same way as
 * {@code SecurityProperties} rather than scattered {@code @Value} annotations.
 */
@Component
@ConfigurationProperties(prefix = "app.documents")
public class DocumentProperties {

    /** Days before expiry at which a document starts being reported as EXPIRING_SOON. */
    private int expiryWarningDays = 30;

    public int getExpiryWarningDays() {
        return expiryWarningDays;
    }

    public void setExpiryWarningDays(int expiryWarningDays) {
        this.expiryWarningDays = expiryWarningDays;
    }
}
