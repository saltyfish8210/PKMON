package edu.pkmon.capture.service;

import edu.pkmon.capture.domain.CaptureRecord;
import edu.pkmon.capture.domain.Spawn;
import edu.pkmon.capture.domain.SpawnSourceType;
import edu.pkmon.capture.dto.CaptureDtos.CollectionStatsResponse;
import edu.pkmon.capture.dto.CaptureDtos.CollectionSummaryResponse;
import edu.pkmon.capture.dto.CaptureDtos.StatItem;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;

import java.time.Duration;
import java.time.Instant;
import java.util.List;
import java.util.stream.Collectors;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertTrue;

/**
 * 统计口径边界单测（最终轮 12-15，董欣毓）。
 *
 * <p>硬约束：{@code GET /collection/stats?by=week|region|species} 三种口径的条目合计，
 * 必须严格等于 {@code GET /collection/summary} 的 {@code captureCount}；
 * 并在 0 值、跨周、区域过滤、单条收录四个边界上逐项卡住。</p>
 *
 * <p>使用固定时钟（{@link CaptureTestSupport}）与内存仓储替身，不依赖真实时间与数据库：
 * 以 NOW 为"现在"，所有收录时刻都是 NOW 减去确定偏移，周桶归属可精确断言。</p>
 */
class StatsCaliberBoundaryTest {

    private static final String USER = "user-stats";
    private static final String OTHER = "user-stats-other";
    private static final String SIEGE = "siege_lion";
    private static final String OTTER = "wave_otter";
    private static final String FOX = "fern_fox";

    /** 固定"现在"：2026-12-16 12:00:00 UTC。 */
    private static final Instant NOW = Instant.parse("2026-12-16T12:00:00Z");

    private CaptureTestSupport support;

    @BeforeEach
    void setUp() {
        support = new CaptureTestSupport(NOW);
    }

    /** 造一条收录：遭遇归属指定区域/物种，收录时刻为 at。 */
    private void seed(String userId, String spawnId, String regionId, String speciesId, Instant at) {
        support.spawns.save(new Spawn(spawnId, userId, regionId, speciesId,
                SpawnSourceType.DEV_SIMULATED, at.plusSeconds(600)));
        support.records.save(new CaptureRecord("rec-" + spawnId, userId, spawnId, "ch-" + spawnId, at));
    }

    private CollectionStatsResponse stats(String by) {
        return support.collectionService.stats(USER, by);
    }

    private static int sum(CollectionStatsResponse stats) {
        return stats.items().stream().mapToInt(StatItem::count).sum();
    }

    private static int countOf(CollectionStatsResponse stats, String key) {
        return stats.items().stream().filter(item -> item.key().equals(key))
                .mapToInt(StatItem::count).sum();
    }

    private static List<String> keys(CollectionStatsResponse stats) {
        return stats.items().stream().map(StatItem::key).collect(Collectors.toList());
    }

    /**
     * 核心口径断言：三口径各自（1）total 等于 summary.captureCount，
     * （2）所有条目 count 之和等于 total。
     */
    private void assertThreeCalibersEqualSummary(int expectedCaptureCount) {
        CollectionSummaryResponse summary = support.collectionService.summary(USER);
        assertEquals(expectedCaptureCount, summary.captureCount(), "summary.captureCount 前提值");

        for (String by : List.of("week", "region", "species")) {
            CollectionStatsResponse s = stats(by);
            assertEquals(by, s.by(), "统计维度回显");
            assertEquals(expectedCaptureCount, s.total(), by + " 口径 total 应等于 summary.captureCount");
            assertEquals(expectedCaptureCount, sum(s), by + " 口径条目合计应等于 summary.captureCount");
        }
    }

    // ---------------------------------------------------------------- 0 值

    @Test
    @DisplayName("TC-B01 0 值：无收录时三口径条目骨架完整且全为 0，合计 = summary = 0")
    void zeroValues() {
        assertThreeCalibersEqualSummary(0);

        CollectionStatsResponse week = stats("week");
        assertEquals(List.of("W1", "W2", "W3", "W4", "W5", "W6", "W7", "W8"), keys(week),
                "周口径固定返回最近 8 周（W1 最旧 → W8 本周）");
        assertTrue(week.items().stream().allMatch(item -> item.count() == 0), "无收录时 8 周均为 0");
        assertEquals("第1周", week.items().get(0).label());
        assertEquals("第8周", week.items().get(7).label());

        CollectionStatsResponse region = stats("region");
        assertEquals(List.of("library", "lake", "dorm", "east_gate", "boya_tower"), keys(region),
                "区域口径固定列出 5 个校园区域（无收录也要有 0 值行）");
        assertEquals(List.of("图书馆", "未名湖", "宿舍区", "东门", "博雅塔"),
                region.items().stream().map(StatItem::label).collect(Collectors.toList()));
        assertTrue(region.items().stream().allMatch(item -> item.count() == 0));

        CollectionStatsResponse species = stats("species");
        assertEquals(8, species.items().size(), "物种口径返回目录全部 8 个物种（未收为 0）");
        assertTrue(species.items().stream().allMatch(item -> item.count() == 0));

        // 省略 by / 空串都按默认 week 口径返回，且仍是 0 值骨架
        assertEquals("week", support.collectionService.stats(USER, null).by());
        assertEquals("week", support.collectionService.stats(USER, "  ").by());
        assertEquals(0, sum(support.collectionService.stats(USER, null)));
    }

    // ---------------------------------------------------------------- 单条收录

    @Test
    @DisplayName("TC-B02 单条收录：1 条收录在三口径中各落到唯一桶，合计 = summary = 1")
    void singleCapture() {
        seed(USER, "spawn-one", "library", SIEGE, NOW.minus(Duration.ofHours(2)));

        assertThreeCalibersEqualSummary(1);

        CollectionStatsResponse week = stats("week");
        assertEquals(1, countOf(week, "W8"), "2 小时前的收录应落在本周桶 W8");
        assertEquals(7, week.items().stream().filter(item -> item.count() == 0).count());

        CollectionStatsResponse region = stats("region");
        assertEquals(1, countOf(region, "library"));
        assertEquals(0, countOf(region, "lake") + countOf(region, "dorm")
                + countOf(region, "east_gate") + countOf(region, "boya_tower"));

        CollectionStatsResponse species = stats("species");
        assertEquals(1, countOf(species, SIEGE));
        assertEquals(1, species.items().stream().filter(item -> item.count() == 1).count(),
                "只有被收录的 1 个物种计数为 1，其余物种必须保持 0");
    }

    // ---------------------------------------------------------------- 跨周

    @Test
    @DisplayName("TC-B03 跨周：同一/不同物种分散在多周，各周桶分别计数且合计不丢")
    void crossWeekBucketing() {
        // NOW = 2026-12-16 12:00Z。周桶：本周=W8，1 周前=W7，2 周前=W6，≥7 周前钳到 W1。
        seed(USER, "cw-0", "library", SIEGE, NOW.minus(Duration.ofHours(1)));       // W8
        seed(USER, "cw-1", "lake", SIEGE, NOW.minus(Duration.ofDays(7)).minusSeconds(3600)); // W7
        seed(USER, "cw-2", "dorm", OTTER, NOW.minus(Duration.ofDays(15)));           // W6
        seed(USER, "cw-3", "east_gate", FOX, NOW.minus(Duration.ofDays(60)));        // 8 周前 → 钳到 W1

        assertThreeCalibersEqualSummary(4);

        CollectionStatsResponse week = stats("week");
        assertEquals(1, countOf(week, "W8"));
        assertEquals(1, countOf(week, "W7"));
        assertEquals(1, countOf(week, "W6"));
        assertEquals(1, countOf(week, "W1"), "超过 8 周的旧收录钳到 W1，不能丢弃（否则合计小于 summary）");
        assertEquals(0, countOf(week, "W2") + countOf(week, "W3") + countOf(week, "W4") + countOf(week, "W5"));

        // 同一物种跨两周收录：周桶里分属两周，物种口径里合并为 2
        CollectionStatsResponse species = stats("species");
        assertEquals(2, countOf(species, SIEGE), "攻城狮在 W8 与 W7 各收录一次，物种口径合计 2");
        assertEquals(1, countOf(species, OTTER));
        assertEquals(1, countOf(species, FOX));
    }

    // ---------------------------------------------------------------- 区域过滤

    @Test
    @DisplayName("TC-B04 区域过滤：5 个固定区域逐桶计数，library_entrance 归并到 library")
    void regionFolding() {
        seed(USER, "rg-1", "library", SIEGE, NOW.minus(Duration.ofHours(3)));
        seed(USER, "rg-2", "library", SIEGE, NOW.minus(Duration.ofHours(4)));
        seed(USER, "rg-3", "lake", OTTER, NOW.minus(Duration.ofHours(5)));
        seed(USER, "rg-4", "library_entrance", FOX, NOW.minus(Duration.ofHours(6))); // 遗留演示区域 → 图书馆

        assertThreeCalibersEqualSummary(4);

        CollectionStatsResponse region = stats("region");
        assertEquals(5, region.items().size(), "区域口径只列出 5 个校园区域，library_entrance 不单独成行");
        assertEquals(3, countOf(region, "library"), "2 条 library + 1 条 library_entrance 合并为 3");
        assertEquals(1, countOf(region, "lake"));
        assertEquals(0, countOf(region, "dorm"));
        assertEquals(0, countOf(region, "east_gate"));
        assertEquals(0, countOf(region, "boya_tower"));
    }

    @Test
    @DisplayName("TC-B05 区域过滤：只统计本人收录，他人记录不计入；区外记录不丢计数")
    void regionFilterIsolation() {
        seed(USER, "iso-1", "dorm", SIEGE, NOW.minus(Duration.ofHours(1)));
        seed(OTHER, "iso-x1", "dorm", OTTER, NOW.minus(Duration.ofHours(1)));
        seed(OTHER, "iso-x2", "lake", FOX, NOW.minus(Duration.ofHours(2)));

        CollectionStatsResponse region = stats("region");
        assertEquals(1, countOf(region, "dorm"), "他人收录不得混入本人区域统计");
        assertEquals(0, countOf(region, "lake"), "他人 lake 收录不得计入");
        assertThreeCalibersEqualSummary(1);

        // 非 5 个校园区域（如自定义/区外地点）的收录：单列一行计数，合计仍等于 summary，不能悄悄丢
        seed(USER, "iso-2", "lab_building", OTTER, NOW.minus(Duration.ofHours(2)));
        CollectionStatsResponse after = stats("region");
        assertEquals(6, after.items().size());
        assertEquals(1, countOf(after, "dorm"));
        assertEquals(1, countOf(after, "lab_building"));
        assertThreeCalibersEqualSummary(2);
    }

    // ---------------------------------------------------------------- 综合锁死

    @Test
    @DisplayName("TC-B06 三口径合计 = summary：混合数据（多周/多区域/多物种/多用户）逐项恒等")
    void threeCalibersAlwaysEqualSummary() {
        // 同一周多条 + 跨周 + 同物种重复 + 遗留区域 + 他账号干扰
        seed(USER, "mix-0", "library", SIEGE, NOW.minus(Duration.ofHours(1)));
        seed(USER, "mix-1", "library", SIEGE, NOW.minus(Duration.ofHours(2)));
        seed(USER, "mix-2", "library_entrance", SIEGE, NOW.minus(Duration.ofDays(2)));
        seed(USER, "mix-3", "lake", OTTER, NOW.minus(Duration.ofDays(8)));
        seed(USER, "mix-4", "dorm", OTTER, NOW.minus(Duration.ofDays(9)));
        seed(USER, "mix-5", "east_gate", FOX, NOW.minus(Duration.ofDays(20)));
        seed(USER, "mix-6", "boya_tower", FOX, NOW.minus(Duration.ofDays(70)));
        seed(OTHER, "mix-x", "library", FOX, NOW.minus(Duration.ofHours(1)));

        CollectionSummaryResponse summary = support.collectionService.summary(USER);
        assertEquals(7, summary.captureCount());
        assertEquals(3, summary.collectedSpeciesCount());
        assertThreeCalibersEqualSummary(7);

        // 周口径逐桶：W8=3（1h/2h/2d 前）、W7=2（8d/9d 前）、W6=1（20d 前）、W1=1（70d 前钳到 W1）
        CollectionStatsResponse week = stats("week");
        assertEquals(3, countOf(week, "W8"));
        assertEquals(2, countOf(week, "W7"));
        assertEquals(1, countOf(week, "W6"));
        assertEquals(1, countOf(week, "W1"));

        // 区域口径：library = 2 + library_entrance 1 = 3，其余各 1；他人数据不参与
        CollectionStatsResponse region = stats("region");
        assertEquals(3, countOf(region, "library"));
        assertEquals(1, countOf(region, "lake"));
        assertEquals(1, countOf(region, "dorm"));
        assertEquals(1, countOf(region, "east_gate"));
        assertEquals(1, countOf(region, "boya_tower"));

        // 物种口径：SIEGE 3、OTTER 2、FOX 2
        CollectionStatsResponse species = stats("species");
        assertEquals(3, countOf(species, SIEGE));
        assertEquals(2, countOf(species, OTTER));
        assertEquals(2, countOf(species, FOX));
    }
}
