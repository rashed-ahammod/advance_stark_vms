package com.example.stark_group_vms.dto;

/**
 * Everything needed to write a photo back to the client.
 *
 * <p>No file name, unlike {@link DocumentDownload}: a photo is served inline for
 * an image tag to render, not offered as a download, so the name it happened to
 * have on the uploader's machine is of no use to anyone and is not stored.
 */
public record PhotoDownload(
        String contentType,
        byte[] content
) {
}
