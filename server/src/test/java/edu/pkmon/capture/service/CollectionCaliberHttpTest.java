package edu.pkmon.capture.service;

import edu.pkmon.demo.PkmonApplication;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.autoconfigure.web.servlet.AutoConfigureMockMvc;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.test.context.ActiveProfiles;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.MvcResult;

import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;

import edu.pkmon.capture.domain.Challenge;
import edu.pkmon.capture.domain.ChallengeStatus;
import edu.pkmon.capture.domain.CaptureRecord;
import edu.pkmon.capture.repository.Repositories.CaptureRecordRepository;
import edu.pkmon.capture.repository.Repositories.ChallengeRepository;

import java.time.Instant;
import java.util.List;
import java.util.UUID;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertTrue;
import static org.springframework.http.MediaType.APPLICATION_JSON;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

/**
 * 口径统一验收（胡豪 11/30）：同一账号依次调 GET /collection/summary、/collection/dex、
 * /collection/bag，三处数字必须互相对得上。这条测试以后谁改坏口径就会被测出来。
 *
 * <p>dev profile 走 JDBC 真库（与演示包一致的开发链路）：开发替身 userId 带 dev: 前缀，
 * 外键要求 users/spawns/challenges 行存在。每次运行先清掉本测试用户的历史数据，
 * 避免文件库累计影响计数断言。</p>
 */
@SpringBootTest(classes = PkmonApplication.class, properties = "spring.datasource.url=jdbc:h2:mem:caliber;DB_CLOSE_DELAY=-1")
@AutoConfigureMockMvc
@ActiveProfiles("dev")
class CollectionCaliberHttpTest {

    private static final String USER_A = "dev:caliber-user-a";
    private static final String USER_B = "dev:caliber-user-b";
    private static final String HEADER_A = "caliber-user-a";
    private static final String HEADER_B = "caliber-user-b";
    private static final String SPECIES = "siege_lion";
    private static final String QUESTION = "hello_world_001";
    private static final List<String> DEV_USERS = List.of(USER_A, USER_B);

    @Autowired
    private MockMvc mvc;

    @Autowired
    private JdbcTemplate jdbc;

    @Autowired
    private ChallengeRepository challenges;

    @Autowired
    private CaptureRecordRepository captureRecords;

    private final ObjectMapper json = new ObjectMapper();

    /** 各用例重置测试账号，保证计数断言从零开始。 */
    @BeforeEach
    void resetTestUsers() {
        jdbc.update("delete from capture_records where user_id in (?, ?)", USER_A, USER_B);
        jdbc.update("delete from answer_attempts where challenge_id in"
                + " (select c.challenge_id from challenges c"
                + " join spawns s on s.spawn_id = c.spawn_id where s.user_id in (?, ?))",
                USER_A, USER_B);
        jdbc.update("delete from challenges where spawn_id in"
                + " (select spawn_id from spawns where user_id in (?, ?))", USER_A, USER_B);
        jdbc.update("delete from spawns where user_id in (?, ?)", USER_A, USER_B);
        for (String userId : DEV_USERS) {
            jdbc.update("merge into users key(user_id) values (?, ?, '$2a$10$testhash', ?, CURRENT_TIMESTAMP)",
                    userId, userId, "口径测试");
        }
    }

    @Test
    @DisplayName("同一账号 summary/dex/bag 三处数字互相对得上")
    void threeViewsAgreeForSameAccount() throws Exception {
        // 两次遭遇，同一物种：收录后 物种数=1、记录数=2，最能暴露口径不一致
        String spawnA = devSpawn(HEADER_A);
        String spawnB = devSpawn(HEADER_A);
        capture(USER_A, spawnA);
        capture(USER_A, spawnB);

        String summary = mvc.perform(get("/api/v1/collection/summary").header("X-Dev-User", HEADER_A))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.code").value(0))
                .andExpect(jsonPath("$.data.collectedSpeciesCount").value(1))
                .andExpect(jsonPath("$.data.captureCount").value(2))
                .andReturn().getResponse().getContentAsString();

        String dex = mvc.perform(get("/api/v1/collection/dex").header("X-Dev-User", HEADER_A))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.code").value(0))
                .andExpect(jsonPath("$.data.collectedSpeciesCount").value(1))
                .andExpect(jsonPath("$.data.entries.length()").value(8))
                .andExpect(jsonPath("$.data.entries[0].speciesId").value(SPECIES))
                .andExpect(jsonPath("$.data.entries[0].count").value(2))
                .andReturn().getResponse().getContentAsString();

        String bag = mvc.perform(get("/api/v1/collection/bag").header("X-Dev-User", HEADER_A))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.code").value(0))
                .andExpect(jsonPath("$.data.totalCount").value(2))
                .andExpect(jsonPath("$.data.speciesCount").value(1))
                .andExpect(jsonPath("$.data.entries.length()").value(1))
                .andExpect(jsonPath("$.data.entries[0].count").value(2))
                .andReturn().getResponse().getContentAsString();

        // 独立重算派生关系，而不是只看各自字段：三处必须同源
        JsonNode summaryData = json.readTree(summary).path("data");
        JsonNode dexData = json.readTree(dex).path("data");
        JsonNode bagData = json.readTree(bag).path("data");
        assertEquals(summaryData.path("collectedSpeciesCount").asInt(),
                dexData.path("collectedSpeciesCount").asInt(), "summary 与 dex 的物种数不一致");
        assertEquals(summaryData.path("captureCount").asInt(),
                bagData.path("totalCount").asInt(), "summary 与 bag 的收录数不一致");
        int dexCaptureSum = 0;
        for (JsonNode entry : dexData.path("entries")) {
            dexCaptureSum += entry.path("count").asInt();
        }
        assertEquals(bagData.path("totalCount").asInt(), dexCaptureSum,
                "图鉴收录次数合计与背包条数不一致");
        for (JsonNode item : bagData.path("entries")) {
            assertEquals(SPECIES, item.path("speciesId").asText(), "背包物种归属错误");
        }
    }

    @Test
    @DisplayName("口径按账号隔离：另一账号三处都是零")
    void caliberIsPerAccount() throws Exception {
        String spawn = devSpawn(HEADER_B);
        capture(USER_B, spawn);

        mvc.perform(get("/api/v1/collection/summary").header("X-Dev-User", HEADER_A))
                .andExpect(jsonPath("$.data.collectedSpeciesCount").value(0))
                .andExpect(jsonPath("$.data.captureCount").value(0));
        mvc.perform(get("/api/v1/collection/dex").header("X-Dev-User", HEADER_A))
                .andExpect(jsonPath("$.data.collectedSpeciesCount").value(0))
                .andExpect(jsonPath("$.data.entries.length()").value(8));
        mvc.perform(get("/api/v1/collection/bag").header("X-Dev-User", HEADER_A))
                .andExpect(jsonPath("$.data.totalCount").value(0))
                .andExpect(jsonPath("$.data.entries.length()").value(0));
        mvc.perform(get("/api/v1/collection/bag").header("X-Dev-User", HEADER_B))
                .andExpect(jsonPath("$.data.totalCount").value(1));
    }

    private String devSpawn(String ownerHeader) throws Exception {
        MvcResult result = mvc.perform(post("/api/v1/dev/spawns")
                        .header("X-Dev-User", ownerHeader)
                        .contentType(APPLICATION_JSON)
                        .content("{\"regionId\":\"library_entrance\",\"speciesId\":\"" + SPECIES + "\"}"))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.code").value(0))
                .andReturn();
        JsonNode data = json.readTree(result.getResponse().getContentAsString()).path("data");
        assertTrue(data.hasNonNull("spawnId"), "开发遭遇必须返回 spawnId");
        return data.path("spawnId").asText();
    }

    /** 走真实持久化链路建挑战行与收录行（capture_records 外键要求 challenges 行存在）。 */
    private void capture(String userId, String spawnId) {
        String challengeId = UUID.randomUUID().toString(); // 列宽 VARCHAR(36)，纯 UUID 恰好放下
        challenges.save(new Challenge(challengeId, userId, spawnId, QUESTION,
                ChallengeStatus.CAPTURED, Instant.now().plusSeconds(3600)));
        captureRecords.save(new CaptureRecord(UUID.randomUUID().toString(), userId, spawnId,
                challengeId, Instant.now()));
    }
}
