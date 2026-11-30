package edu.pkmon.study.domain;

import java.time.Instant;

/**
 * 区域事件（越界 EXIT 与恢复/进入 ENTER）。
 */
public record RegionEvent(
        String eventId,
        String taskId,
        String eventType,
        Instant occurredAt,
        double latitude,
        double longitude,
        long effectiveSeconds
) {
    public static final String ENTER = "ENTER";
    public static final String EXIT = "EXIT";
}
