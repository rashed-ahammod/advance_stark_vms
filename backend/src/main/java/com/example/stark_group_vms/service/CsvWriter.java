package com.example.stark_group_vms.service;

import java.math.BigDecimal;
import java.util.List;

/**
 * Builds a CSV the way RFC 4180 says, which is the only reason this is a class
 * rather than a {@code String.join}.
 *
 * <p>A vehicle number is safe to concatenate; a workshop's name, a driver's
 * address or a note is not. One comma in an address shifts every later column of
 * that row, and the file still opens - silently wrong. So every field is escaped
 * by the same method, and nothing is appended any other way.
 */
class CsvWriter {

    /**
     * Excel on Windows reads a UTF-8 file without a byte order mark as the system
     * code page, which turns every Bengali name into rubbish. The mark costs three
     * bytes and is ignored by everything else that reads CSV.
     */
    static final byte[] BYTE_ORDER_MARK = {(byte) 0xEF, (byte) 0xBB, (byte) 0xBF};

    /** CRLF, as RFC 4180 specifies; Excel and LibreOffice both expect it. */
    private static final String ROW_END = "\r\n";

    private final StringBuilder builder = new StringBuilder();

    void writeRow(List<?> values) {
        for (int index = 0; index < values.size(); index++) {
            if (index > 0) {
                builder.append(',');
            }
            builder.append(escape(values.get(index)));
        }
        builder.append(ROW_END);
    }

    String build() {
        return builder.toString();
    }

    /**
     * Null becomes an empty field, not the four letters "null": a spreadsheet
     * column of empty cells reads as "not recorded", which is what null means.
     */
    private String escape(Object value) {
        if (value == null) {
            return "";
        }
        String text = value instanceof BigDecimal decimal
                ? decimal.toPlainString()
                : String.valueOf(value);
        if (text.indexOf(',') < 0 && text.indexOf('"') < 0
                && text.indexOf('\n') < 0 && text.indexOf('\r') < 0) {
            return text;
        }
        // Quoted, and any quote inside doubled - the escape RFC 4180 defines.
        return '"' + text.replace("\"", "\"\"") + '"';
    }
}
