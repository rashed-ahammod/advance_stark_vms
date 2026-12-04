package com.example.stark_group_vms.dto;

/**
 * A finished CSV and the name to offer it under.
 *
 * @param fileName includes the date the export was taken, because a folder of
 *                 downloads with five files called {@code vehicles.csv} tells
 *                 nobody which is which
 * @param content the whole file, UTF-8 with a byte order mark
 */
public record CsvExport(
        String fileName,
        byte[] content
) {
}
