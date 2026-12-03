package com.example.stark_group_vms.dto;

/** Everything needed to write a document back to the client as a file. */
public record DocumentDownload(
        String fileName,
        String contentType,
        byte[] content
) {
}
