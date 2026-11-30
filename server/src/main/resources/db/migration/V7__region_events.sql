-- V7 越界与恢复事件记录表：region_events
-- 依据：M07 董欣毓手册 3-2 节，记录任务中的 ENTER / EXIT 事件

CREATE TABLE region_events (
    event_id          VARCHAR(36) PRIMARY KEY,
    task_id           VARCHAR(36) NOT NULL REFERENCES study_tasks (task_id),
    event_type        VARCHAR(16) NOT NULL, -- ENTER / EXIT
    occurred_at       TIMESTAMP WITH TIME ZONE NOT NULL,
    latitude          DOUBLE NOT NULL,
    longitude         DOUBLE NOT NULL,
    effective_seconds BIGINT NOT NULL
);

CREATE INDEX idx_region_events_task ON region_events (task_id, occurred_at);
