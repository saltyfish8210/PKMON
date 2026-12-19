package edu.pkmon.common;

import edu.pkmon.demo.PkmonApplication;
import edu.pkmon.study.domain.Region;
import edu.pkmon.study.port.TaskRepository;
import edu.pkmon.study.repository.InMemoryTaskRepository;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.test.context.ActiveProfiles;
import org.springframework.test.context.TestPropertySource;

import java.io.IOException;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.LinkedHashMap;
import java.util.Map;
import java.util.regex.Matcher;
import java.util.regex.Pattern;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertNotNull;
import static org.junit.jupiter.api.Assertions.assertTrue;

/**
 * 区域数据对齐回归（最终轮 12-15，董欣毓）。
 *
 * <p>硬约束：{@code regions} 表的 5 个校园区域（library / lake / dorm / east_gate / boya_tower）
 * 与客户端的 {@code client/lib/core/geo/campus_points.dart} 逐条一致——中心经纬度与进入半径
 * 都直接以 dart 常量为准（真值来源），不再在服务端另写一份手抄数字。任何一侧改了坐标而另一侧
 * 没同步，本用例就会失败，保证「每条坐标比对表」在 CI 中可重复核验。</p>
 *
 * <p>V6 写入中心坐标，V10 按 dart 文件的 radius 修正 4 个区域的进入半径（exit = enter + 20）；
 * 内存仓储（默认 / 测试 profile 的演示替身）与 JDBC 表保持同一组数值。</p>
 */
@SpringBootTest(classes = PkmonApplication.class)
@ActiveProfiles("test")
@TestPropertySource(properties = {
        "pkmon.study.in-memory-store=false",
        "pkmon.capture.in-memory-store=false"})
class RegionAlignmentTest {

    /** 5 个校园区域（与 campus_points.dart 的 id 一一对应，顺序即地图展示顺序）。 */
    private static final String[] CAMPUS_IDS = {"library", "lake", "dorm", "east_gate", "boya_tower"};

    @Autowired
    private JdbcTemplate jdbc;

    @Autowired
    private TaskRepository jdbcRepository;

    /** 解析 campus_points.dart：id → {lat, lng, radius}。 */
    private static Map<String, double[]> readCampusPoints() throws IOException {
        Path dart = locateCampusPoints();
        String text = Files.readString(dart, StandardCharsets.UTF_8);
        Pattern point = Pattern.compile(
                "id:\\s*'([^']+)'[\\s\\S]*?position:\\s*LatLng\\(\\s*([0-9.]+)\\s*,\\s*([0-9.]+)\\s*\\)"
                        + "[\\s\\S]*?radius:\\s*([0-9.]+)");
        Map<String, double[]> points = new LinkedHashMap<>();
        Matcher m = point.matcher(text);
        while (m.find()) {
            points.put(m.group(1), new double[]{
                    Double.parseDouble(m.group(2)),
                    Double.parseDouble(m.group(3)),
                    Double.parseDouble(m.group(4))});
        }
        assertEquals(CAMPUS_IDS.length, points.size(),
                "campus_points.dart 应恰好解析出 5 个校园地点，实际：" + points.keySet());
        for (String id : CAMPUS_IDS) {
            assertTrue(points.containsKey(id), "campus_points.dart 缺少地点 " + id);
        }
        return points;
    }

    private static Path locateCampusPoints() {
        Path direct = Path.of("client", "lib", "core", "geo", "campus_points.dart");
        if (Files.exists(direct)) return direct;
        Path sibling = Path.of("..", "client", "lib", "core", "geo", "campus_points.dart");
        if (Files.exists(sibling)) return sibling;
        throw new IllegalStateException("找不到 campus_points.dart，工作目录：" + Path.of("").toAbsolutePath());
    }

    @Test
    @DisplayName("regions 表：5 个区域的中心经纬度、进入半径与 campus_points.dart 逐条一致")
    void regionsTableMatchesCampusPoints() throws IOException {
        Map<String, double[]> dart = readCampusPoints();

        for (String id : CAMPUS_IDS) {
            double[] expected = dart.get(id);
            Map<String, Object> row = jdbc.queryForMap(
                    "select center_latitude, center_longitude, enter_radius_meters, exit_radius_meters,"
                            + " enabled, coordinate_system from regions where region_id = ?", id);
            assertNotNull(row, "regions 表缺少区域 " + id);
            assertEquals(expected[0], ((Number) row.get("center_latitude")).doubleValue(), 1e-9, id + " 纬度");
            assertEquals(expected[1], ((Number) row.get("center_longitude")).doubleValue(), 1e-9, id + " 经度");
            assertEquals(expected[2], ((Number) row.get("enter_radius_meters")).doubleValue(), 1e-9,
                    id + " 进入半径应等于 campus_points.dart 的 radius");
            double exit = ((Number) row.get("exit_radius_meters")).doubleValue();
            assertTrue(exit >= expected[2], id + " 退出半径不得小于进入半径");
            assertEquals(Boolean.TRUE, row.get("enabled"), id + " 应启用");
            assertEquals("GCJ02", row.get("coordinate_system"), id + " 坐标系");
        }
    }

    @Test
    @DisplayName("仓储读取：JDBC 区域定义与 dart 一致，且恰好 5 个校园区域启用")
    void repositoryReadsAlignedRegions() throws IOException {
        Map<String, double[]> dart = readCampusPoints();
        long enabledCampus = 0;
        for (Region region : jdbcRepository.findAllRegions()) {
            if (!java.util.Arrays.asList(CAMPUS_IDS).contains(region.regionId())) continue;
            enabledCampus += region.enabled() ? 1 : 0;
            double[] expected = dart.get(region.regionId());
            assertEquals(expected[0], region.centerLatitude(), 1e-9, region.regionId() + " 纬度");
            assertEquals(expected[1], region.centerLongitude(), 1e-9, region.regionId() + " 经度");
            assertEquals(expected[2], region.enterRadiusMeters(), 1e-9, region.regionId() + " 进入半径");
        }
        assertEquals(5, enabledCampus, "5 个校园区域都应启用");
    }

    @Test
    @DisplayName("内存仓储种子与 JDBC 表同值：避免默认 profile 演示时区域数值漂移")
    void inMemorySeedMatchesDatabase() throws IOException {
        Map<String, double[]> dart = readCampusPoints();
        TaskRepository memory = new InMemoryTaskRepository();
        for (String id : CAMPUS_IDS) {
            Region m = memory.findRegion(id).orElseThrow(() -> new AssertionError("内存仓储缺少区域 " + id));
            Region j = jdbcRepository.findRegion(id).orElseThrow();
            assertEquals(j.centerLatitude(), m.centerLatitude(), 1e-9, id + " 纬度 JDBC/内存不一致");
            assertEquals(j.centerLongitude(), m.centerLongitude(), 1e-9, id + " 经度 JDBC/内存不一致");
            assertEquals(j.enterRadiusMeters(), m.enterRadiusMeters(), 1e-9, id + " 进入半径 JDBC/内存不一致");
            assertEquals(j.exitRadiusMeters(), m.exitRadiusMeters(), 1e-9, id + " 退出半径 JDBC/内存不一致");
            assertEquals(dart.get(id)[2], m.enterRadiusMeters(), 1e-9, id + " 内存进入半径应等于 dart radius");
        }
        Region legacy = memory.findRegion("library_entrance").orElseThrow();
        double[] library = dart.get("library");
        assertEquals(library[0], legacy.centerLatitude(), 1e-9, "library_entrance 中心应已按 V8 对齐图书馆");
        assertEquals(library[1], legacy.centerLongitude(), 1e-9, "library_entrance 中心应已按 V8 对齐图书馆");
    }
}
