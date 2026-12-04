package com.example.stark_group_vms.dto;

import java.time.LocalDateTime;

/**
 * What an upload reports back. Deliberately not the whole vehicle or driver: the
 * only thing that changed is the picture, and {@code photoUpdatedAt} is what the
 * client needs - appended to the photo URL, it makes a replaced photo appear at
 * once instead of being served from a cache under an unchanged address.
 */
public record PhotoResponse(
        Long id,
        String contentType,
        long sizeBytes,
        LocalDateTime photoUpdatedAt
) {
}
