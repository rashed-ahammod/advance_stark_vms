package com.example.stark_group_vms.config;

import org.springframework.boot.context.properties.ConfigurationProperties;
import org.springframework.stereotype.Component;

/**
 * Limits on CSV exports. Bound the same way as the other {@code app.*} settings.
 */
@Component
@ConfigurationProperties(prefix = "app.export")
public class ExportProperties {

    /**
     * Most rows one export may contain. An export above this is refused before a
     * byte is written, rather than truncated: a CSV that is missing rows but looks
     * complete is worse than no CSV at all.
     */
    private int maxRows = 10_000;

    /**
     * How many rows are read from the database at a time while writing. An export
     * reads through the list services, so this cannot exceed the page size they
     * accept; {@code ExportService} clamps it to that cap rather than letting a
     * misconfiguration turn every export into a 400.
     */
    private int pageSize = 100;

    public int getMaxRows() {
        return maxRows;
    }

    public void setMaxRows(int maxRows) {
        this.maxRows = maxRows;
    }

    public int getPageSize() {
        return pageSize;
    }

    public void setPageSize(int pageSize) {
        this.pageSize = pageSize;
    }
}
