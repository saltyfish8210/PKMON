package edu.pkmon.study.repository;

import edu.pkmon.study.domain.LocationSample;
import edu.pkmon.study.domain.Region;
import edu.pkmon.study.domain.RejectionReason;
import edu.pkmon.study.domain.StudyTask;
import edu.pkmon.study.port.TaskRepository;

import java.util.HashMap;
import java.util.Map;
import java.util.Optional;
import java.util.concurrent.ConcurrentHashMap;

/**
 * 内存实现：第三阶段接 JDBC 前用于开发、演示与自动化测试。
 *
 * <p>不做数据库唯一约束，活动任务唯一与样本唯一由本类的同步方法与调用方行锁语义近似保证；
 * 并发触发保护在真实实现里必须由数据库约束兜底，不能依赖本类。</p>
 */
public final class InMemoryTaskRepository implements TaskRepository {

    private final Map<String, StudyTask> tasks = new ConcurrentHashMap<>();
    private final Map<String, Map<String, LocationSample>> samples = new ConcurrentHashMap<>();
    private final Map<String, java.util.List<edu.pkmon.study.domain.RegionEvent>> events = new ConcurrentHashMap<>();
    private final Map<String, Region> regions = new ConcurrentHashMap<>();
    private volatile Region region;

    /**
     * @param region 初始区域，演示与测试使用；真实区域由胡豪的 region 表提供
     */
    public InMemoryTaskRepository(Region region) {
        seedCampusRegions();
        if (region != null) {
            this.region = region;
            this.regions.put(region.regionId(), region);
        }
    }

    public InMemoryTaskRepository() {
        this(null);
    }

    /**
     * 校园区域种子，与数据库迁移保持同源：
     * 中心坐标与进入半径逐条对齐 client/lib/core/geo/campus_points.dart（V6 + V10），
     * 退出半径沿用「enter + 20」的滞后约定（见 V2 列注释）；library_entrance 的中心
     * 已按 V8 修正为图书馆坐标（原 39.9042, 116.4074 为候选占位值）。
     */
    private void seedCampusRegions() {
        regions.put("library", new Region("library", 39.991863, 116.309880, 80.0, 100.0, true, "GCJ02"));
        regions.put("lake", new Region("lake", 39.994330, 116.308210, 120.0, 140.0, true, "GCJ02"));
        regions.put("dorm", new Region("dorm", 40.003065, 116.305994, 150.0, 170.0, true, "GCJ02"));
        regions.put("east_gate", new Region("east_gate", 39.992062, 116.315830, 60.0, 80.0, true, "GCJ02"));
        regions.put("boya_tower", new Region("boya_tower", 39.993917, 116.311881, 60.0, 80.0, true, "GCJ02"));
        regions.put("library_entrance", new Region("library_entrance", 39.991863, 116.309880, 80.0, 100.0, true, "GCJ02"));
    }

    /**
     * 替换区域（测试与演示配置注入用）。
     *
     * @param region 新区域
     */
    public void setRegion(Region region) {
        this.region = region;
        if (region != null) {
            this.regions.put(region.regionId(), region);
        }
    }

    @Override
    public synchronized Optional<StudyTask> findActiveByUser(String userId) {
        return tasks.values().stream()
                .filter(t -> t.userId().equals(userId) && t.state().isActive())
                .findFirst();
    }

    @Override
    public Optional<StudyTask> findById(String taskId) {
        return Optional.ofNullable(tasks.get(taskId));
    }

    @Override
    public Optional<StudyTask> findByStartRequest(String userId, String requestId) {
        return tasks.values().stream()
                .filter(t -> t.userId().equals(userId) && t.startRequestId().equals(requestId))
                .findFirst();
    }

    @Override
    public Optional<StudyTask> findLatestEnded(String userId, String regionId) {
        return tasks.values().stream()
                .filter(t -> t.userId().equals(userId) && t.regionId().equals(regionId) && t.endedAt() != null)
                .max((a, b) -> a.endedAt().compareTo(b.endedAt()));
    }

    @Override
    public synchronized StudyTask insert(StudyTask task) {
        tasks.put(task.taskId(), task);
        return task;
    }

    @Override
    public void save(StudyTask task) {
        tasks.put(task.taskId(), task);
    }

    @Override
    public Optional<Region> findRegion(String regionId) {
        Region found = regions.get(regionId);
        if (found != null) {
            return Optional.of(found);
        }
        Region current = region;
        return current != null && current.regionId().equals(regionId) ? Optional.of(current) : Optional.empty();
    }

    @Override
    public java.util.List<Region> findAllRegions() {
        return new java.util.ArrayList<>(regions.values());
    }

    @Override
    public Optional<LocationSample> findSample(String taskId, String sampleId) {
        return Optional.ofNullable(samples.getOrDefault(taskId, Map.of()).get(sampleId));
    }

    @Override
    public synchronized void saveSample(String taskId, LocationSample sample, boolean accepted,
            RejectionReason reason) {
        samples.computeIfAbsent(taskId, key -> new HashMap<>()).put(sample.sampleId(), sample);
    }

    @Override
    public java.util.List<LocationSample> findSamplesByTaskId(String taskId) {
        Map<String, LocationSample> taskSamples = samples.get(taskId);
        if (taskSamples == null) {
            return java.util.List.of();
        }
        return taskSamples.values().stream()
                .sorted(java.util.Comparator.comparing(LocationSample::sampledAt))
                .toList();
    }

    @Override
    public void saveRegionEvent(edu.pkmon.study.domain.RegionEvent event) {
        events.computeIfAbsent(event.taskId(), k -> new java.util.concurrent.CopyOnWriteArrayList<>()).add(event);
    }

    @Override
    public java.util.List<edu.pkmon.study.domain.RegionEvent> findEventsByTaskId(String taskId) {
        return events.getOrDefault(taskId, java.util.List.of()).stream()
                .sorted(java.util.Comparator.comparing(edu.pkmon.study.domain.RegionEvent::occurredAt))
                .toList();
    }
}
