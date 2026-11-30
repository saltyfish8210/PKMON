package edu.pkmon.study.dto;

import java.util.List;

/**
 * 轨迹视图（GET /study/tasks/{taskId}/track 返回结构）。
 */
public record TrackView(
        String taskId,
        List<TrackPoint> points
) {
    public record TrackPoint(
            String t,
            double lat,
            double lng,
            double accuracy,
            boolean valid,
            String state
    ) {}
}
