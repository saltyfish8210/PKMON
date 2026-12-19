package edu.pkmon.study;

import edu.pkmon.study.domain.DwellEvaluator;
import edu.pkmon.study.domain.DwellRules;
import edu.pkmon.study.domain.Geo;
import edu.pkmon.study.domain.LocationSample;
import edu.pkmon.study.domain.Region;
import edu.pkmon.study.domain.RejectionReason;
import edu.pkmon.study.dto.SampleResult;
import edu.pkmon.study.dto.TaskView;
import edu.pkmon.study.dto.TrackView;
import edu.pkmon.study.port.SpawnGateway;
import edu.pkmon.study.repository.InMemoryTaskRepository;
import edu.pkmon.study.service.DwellStudyTaskService;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;

import java.time.Clock;
import java.time.Instant;
import java.time.ZoneId;
import java.time.ZoneOffset;
import java.util.List;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertNotNull;
import static org.junit.jupiter.api.Assertions.assertTrue;

/**
 * 轨迹无效样本复核（最终轮 12-16，董欣毓）。
 *
 * <p>验收：精度 &gt; 50m、区外点标 valid=false 且仍返回；一条轨迹里能看到有效与无效。
 * 使用 V10 对齐后的真实校园区域（library：39.991863, 116.309880，进入半径 80m）与固定时钟，
 * 锁定三件事：① 无效样本不丢点、顺序不变；② valid 判定按规则阈值与进入半径；③ 阈值跟随
 * {@link DwellRules} 配置（生产 50m），不在服务层另写一份魔法数字。</p>
 */
class TrackInvalidSampleReviewTest {

    private static final Instant BASE = Instant.parse("2026-12-16T02:00:00Z");
    private static final String USER = "user-track";

    private MutableClock clock;
    private InMemoryTaskRepository repository;
    private DwellStudyTaskService service;

    @BeforeEach
    void setUp() {
        clock = new MutableClock(BASE);
        DwellRules rules = DwellRules.testRules(); // maxAccuracy=50, enter=80, exit=100, gap=30
        repository = new InMemoryTaskRepository(); // 默认种子：5 个真实校园区域 + library_entrance
        service = new DwellStudyTaskService(repository, new NoopSpawnGateway(), new DwellEvaluator(rules), clock);
    }

    private static LocationSample sample(String id, double lat, double lng, double accuracy, long seconds) {
        return new LocationSample(id, lat, lng, accuracy, BASE.plusSeconds(seconds), "GCJ02", "GPS");
    }

    @Test
    @DisplayName("TC-T01 一条轨迹同时含有效/无效点：精度>50m 与区外点 valid=false 但仍返回")
    void trackContainsValidAndInvalidSamples() {
        Region library = repository.findRegion("library").orElseThrow();
        double lat = library.centerLatitude();
        double lng = library.centerLongitude();
        assertEquals(80.0, library.enterRadiusMeters(), 1e-9, "library 进入半径应为 V10 对齐值 80m");

        TaskView task = service.startTask(USER, "library", "req-track-review", "GPS");
        clock.set(BASE);

        // s1 有效：区内、精度 12m
        SampleResult r1 = service.submitSample(USER, task.taskId(), sample("s1", lat, lng, 12.0, 0));
        assertTrue(r1.sampleAccepted());

        // s2 无效（精度）：区内、精度 60m > 50m —— 规则拒收，但仍应出现在轨迹里
        clock.set(BASE.plusSeconds(5));
        SampleResult r2 = service.submitSample(USER, task.taskId(), sample("s2", lat + 0.00002, lng, 60.0, 5));
        assertFalse(r2.sampleAccepted());
        assertEquals(RejectionReason.LOW_ACCURACY, r2.rejectionReason());

        // s3 无效（区外）：精度 10m，但距中心约 200m > 进入半径 80m
        clock.set(BASE.plusSeconds(10));
        double outsideLat = Geo.latitudeOffset(lat, 200.0);
        SampleResult r3 = service.submitSample(USER, task.taskId(), sample("s3", outsideLat, lng, 10.0, 10));
        assertTrue(r3.sampleAccepted(), "区外点本身可作为规则输入，但轨迹 valid 必须为 false");

        // s4 边界：精度恰为 50m 且区内 —— 合同是「> 50m 才无效」，50m 应有效
        clock.set(BASE.plusSeconds(15));
        SampleResult r4 = service.submitSample(USER, task.taskId(), sample("s4", lat, lng, 50.0, 15));
        assertTrue(r4.sampleAccepted());

        TrackView track = service.getTaskTrack(USER, task.taskId());
        assertEquals(task.taskId(), track.taskId());
        assertEquals(4, track.points().size(), "无效样本也必须返回：一条轨迹要能看到有效与无效");
        assertEquals(List.of(
                        BASE.toString(),
                        BASE.plusSeconds(5).toString(),
                        BASE.plusSeconds(10).toString(),
                        BASE.plusSeconds(15).toString()),
                track.points().stream().map(TrackView.TrackPoint::t).toList(),
                "轨迹点按时间升序返回，不因非法点被过滤而断序");

        assertTrue(track.points().get(0).valid(), "区内 + 精度 12m 有效");
        assertFalse(track.points().get(1).valid(), "精度 60m > 50m 应标无效");
        assertFalse(track.points().get(2).valid(), "距中心约 200m 在进入半径 80m 外应标无效");
        assertTrue(track.points().get(3).valid(), "精度恰为 50m 不超过阈值，应有效");

        // 无效点保留原始字段，前端才能浅色连线/绘制
        assertEquals(60.0, track.points().get(1).accuracy(), 1e-9);
        assertEquals(lat + 0.00002, track.points().get(1).lat(), 1e-9);
        assertEquals(outsideLat, track.points().get(2).lat(), 1e-9);
        for (TrackView.TrackPoint point : track.points()) {
            assertNotNull(point.state(), "每个点都带驻留状态快照");
        }
    }

    @Test
    @DisplayName("TC-T02 区外判定按进入半径：同精度下 79m 有效、81m 无效")
    void outsideValidDependsOnEnterRadius() {
        Region library = repository.findRegion("library").orElseThrow();
        double lat = library.centerLatitude();
        double lng = library.centerLongitude();
        TaskView task = service.startTask(USER, "library", "req-track-radius", "GPS");
        clock.set(BASE);

        service.submitSample(USER, task.taskId(),
                sample("near", Geo.latitudeOffset(lat, 79.0), lng, 10.0, 0));
        clock.set(BASE.plusSeconds(5));
        service.submitSample(USER, task.taskId(),
                sample("far", Geo.latitudeOffset(lat, 81.0), lng, 10.0, 5));

        TrackView track = service.getTaskTrack(USER, task.taskId());
        assertEquals(2, track.points().size());
        assertTrue(track.points().get(0).valid(), "79m 在进入半径 80m 内应有效");
        assertFalse(track.points().get(1).valid(), "81m 超出进入半径 80m 应无效");
    }

    @Test
    @DisplayName("TC-T03 valid 精度阈值跟随 DwellRules 配置（30m 规则下 40m 判无效，不写死 50m）")
    void validFollowsConfiguredAccuracyRule() {
        DwellRules strict = new DwellRules(80, 100, 30, 30, 5, 30, 60, 1800);
        DwellStudyTaskService strictService = new DwellStudyTaskService(
                new InMemoryTaskRepository(), new NoopSpawnGateway(), new DwellEvaluator(strict), clock);
        Region library = repository.findRegion("library").orElseThrow();
        double lat = library.centerLatitude();
        double lng = library.centerLongitude();
        clock.set(BASE);

        TaskView task = strictService.startTask(USER, "library", "req-track-strict", "GPS");
        strictService.submitSample(USER, task.taskId(), sample("ok", lat, lng, 20.0, 0));
        clock.set(BASE.plusSeconds(5));
        strictService.submitSample(USER, task.taskId(), sample("bad", lat, lng, 40.0, 5));

        TrackView track = strictService.getTaskTrack(USER, task.taskId());
        assertEquals(2, track.points().size());
        assertTrue(track.points().get(0).valid());
        assertFalse(track.points().get(1).valid(), "规则上限 30m 时精度 40m 应无效，不能写死 50m");
    }

    /** 不创建真实遭遇的端口替身（本组用例不触发阈值）。 */
    private static final class NoopSpawnGateway implements SpawnGateway {
        @Override
        public String createStudySpawn(String userId, String regionId, String taskId, Instant now, boolean simulated) {
            throw new AssertionError("本用例不触发遭遇创建");
        }
    }

    /** 可手动推进的时钟替身。 */
    private static final class MutableClock extends Clock {
        private Instant current;

        private MutableClock(Instant start) {
            this.current = start;
        }

        private void set(Instant instant) {
            this.current = instant;
        }

        @Override
        public ZoneId getZone() {
            return ZoneOffset.UTC;
        }

        @Override
        public Clock withZone(ZoneId zone) {
            return this;
        }

        @Override
        public Instant instant() {
            return current;
        }
    }
}
