package edu.pkmon.capture.service;

import edu.pkmon.capture.domain.CaptureRecord;
import edu.pkmon.capture.domain.Spawn;
import edu.pkmon.capture.dto.CaptureDtos.BagEntryView;
import edu.pkmon.capture.dto.CaptureDtos.BagResponse;
import edu.pkmon.capture.dto.CaptureDtos.CollectionStatsResponse;
import edu.pkmon.capture.dto.CaptureDtos.CollectionSummaryResponse;
import edu.pkmon.capture.dto.CaptureDtos.DexEntryView;
import edu.pkmon.capture.dto.CaptureDtos.DexResponse;
import edu.pkmon.capture.dto.CaptureDtos.StatItem;
import edu.pkmon.capture.port.SpeciesCatalog;
import edu.pkmon.capture.repository.Repositories.CaptureRecordRepository;
import edu.pkmon.capture.repository.Repositories.SpawnRepository;
import org.springframework.stereotype.Service;

import java.time.Clock;
import java.time.Instant;
import java.util.ArrayList;
import java.util.Comparator;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;

/**
 * 收藏查询：概览、图鉴、背包三个只读视图，不写入、不发奖。
 *
 * <p>三者口径必须一致：都以 {@code capture_records}（已落库的收录事实）为唯一来源，
 * 通过遭遇取到物种，不读客户端上传的任何计数，也不依赖内存累加。
 */
@Service
public class CollectionService {

    private final SpawnRepository spawns;
    private final CaptureRecordRepository records;
    private final SpeciesCatalog species;
    /** 周维度分桶的"当前时刻"来源；测试注入固定时钟，保证跨周边界可复现。 */
    private final Clock clock;

    public CollectionService(SpawnRepository spawns, CaptureRecordRepository records,
                             SpeciesCatalog species, Clock clock) {
        this.spawns = spawns;
        this.records = records;
        this.species = species;
        this.clock = clock;
    }

    public CollectionSummaryResponse summary(String userId) {
        List<CaptureRecord> captured = records.findByUser(userId);
        Map<String, List<Instant>> bySpecies = capturesBySpecies(captured);
        return new CollectionSummaryResponse(bySpecies.size(), species.totalSpeciesCount(),
                bySpecies.values().stream().mapToInt(List::size).sum());
    }

    /**
     * 图鉴：列出目录中的全部物种，已收的带数量与首次收录时刻，未收的保留占位。
     * 顺序按物种目录顺序，不由收录时间决定，避免"新收的排最前"造成误解。
     */
    public DexResponse dex(String userId) {
        Map<String, List<Instant>> captures = capturesBySpecies(records.findByUser(userId));
        List<DexEntryView> entries = new ArrayList<>();
        int collected = 0;
        for (String speciesId : species.allSpeciesIds()) {
            List<Instant> times = captures.getOrDefault(speciesId, List.of());
            var info = species.details(speciesId).orElseThrow();
            if (times.isEmpty()) {
                entries.add(new DexEntryView(speciesId, info.name(), info.catalogNumber(), info.description(), info.imageKey(), 0, null));
                continue;
            }
            collected++;
            Instant first = times.stream().min(Comparator.naturalOrder()).orElse(null);
            entries.add(new DexEntryView(speciesId, info.name(), info.catalogNumber(), info.description(), info.imageKey(), times.size(), first));
        }
        return new DexResponse(collected, species.totalSpeciesCount(), entries);
    }

    /**
     * 背包：只列出本人实际持有的物种，按最近一次收录时间倒序。
     */
    public BagResponse bag(String userId) {
        Map<String, List<Instant>> captures = capturesBySpecies(records.findByUser(userId));
        List<BagEntryView> entries = new ArrayList<>();
        int total = 0;
        for (Map.Entry<String, List<Instant>> entry : captures.entrySet()) {
            String speciesId = entry.getKey();
            List<Instant> times = entry.getValue();
            total += times.size();
            Instant latest = times.stream().max(Comparator.naturalOrder()).orElse(null);
            String name = species.nameOf(speciesId).orElse(speciesId);
            entries.add(new BagEntryView(speciesId, name, times.size(), latest));
        }
        entries.sort(Comparator.comparing(BagEntryView::latestCapturedAt,
                Comparator.nullsLast(Comparator.reverseOrder())));
        return new BagResponse(total, entries.size(), entries);
    }

    /**
     * 多维度统计（M07 董欣毓，12-03）：week、region、species。
     * 硬要求：三种口径的合计必须等于 GET /collection/summary 的累计数。
     */
    public CollectionStatsResponse stats(String userId, String by) {
        List<CaptureRecord> captured = records.findByUser(userId);
        Map<String, List<Instant>> bySpecies = capturesBySpecies(captured);
        int total = bySpecies.values().stream().mapToInt(List::size).sum();

        String dimension = (by == null || by.isBlank()) ? "week" : by.trim().toLowerCase();
        List<StatItem> items = new ArrayList<>();

        if ("species".equals(dimension)) {
            for (String speciesId : species.allSpeciesIds()) {
                int count = bySpecies.getOrDefault(speciesId, List.of()).size();
                String name = species.nameOf(speciesId).orElse(speciesId);
                items.add(new StatItem(speciesId, name, count));
            }
        } else if ("region".equals(dimension)) {
            Map<String, Integer> counts = new LinkedHashMap<>();
            counts.put("library", 0);
            counts.put("lake", 0);
            counts.put("dorm", 0);
            counts.put("east_gate", 0);
            counts.put("boya_tower", 0);

            for (CaptureRecord record : captured) {
                var spawnOpt = spawns.findById(record.spawnId());
                if (spawnOpt.isPresent()) {
                    String rid = spawnOpt.get().regionId();
                    if ("library_entrance".equals(rid)) {
                        rid = "library";
                    }
                    counts.put(rid, counts.getOrDefault(rid, 0) + 1);
                }
            }

            Map<String, String> labels = Map.of(
                    "library", "图书馆",
                    "lake", "未名湖",
                    "dorm", "宿舍区",
                    "east_gate", "东门",
                    "boya_tower", "博雅塔"
            );

            for (Map.Entry<String, Integer> entry : counts.entrySet()) {
                String key = entry.getKey();
                String label = labels.getOrDefault(key, key);
                items.add(new StatItem(key, label, entry.getValue()));
            }
        } else {
            // "week" 维度：最近 8 周每周收录数（柱状图）
            int[] weekCounts = new int[8];
            Instant now = clock.instant();
            long nowSec = now.getEpochSecond();
            long weekSec = 7L * 24 * 3600;

            for (CaptureRecord record : captured) {
                if (spawns.findById(record.spawnId()).isEmpty()) continue;
                long capSec = record.capturedAt().getEpochSecond();
                long diff = Math.max(0, nowSec - capSec);
                int weeksAgo = (int) (diff / weekSec);
                int bucket = Math.max(0, 7 - weeksAgo);
                weekCounts[bucket]++;
            }

            for (int i = 0; i < 8; i++) {
                String key = "W" + (i + 1);
                String label = "第" + (i + 1) + "周";
                items.add(new StatItem(key, label, weekCounts[i]));
            }
        }

        return new CollectionStatsResponse(dimension, total, items);
    }

    /** 物种 → 该物种的全部收录时刻；遭遇已不存在的记录一律跳过，不猜测物种。 */
    private Map<String, List<Instant>> capturesBySpecies(List<CaptureRecord> captured) {
        Map<String, List<Instant>> bySpecies = new LinkedHashMap<>();
        for (CaptureRecord record : captured) {
            spawns.findById(record.spawnId())
                    .map(Spawn::speciesId)
                    .ifPresent(speciesId -> bySpecies
                            .computeIfAbsent(speciesId, key -> new ArrayList<>())
                            .add(record.capturedAt()));
        }
        return bySpecies;
    }
}
