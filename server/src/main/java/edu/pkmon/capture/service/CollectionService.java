package edu.pkmon.capture.service;

import edu.pkmon.capture.domain.CaptureRecord;
import edu.pkmon.capture.domain.Spawn;
import edu.pkmon.capture.dto.CaptureDtos.BagItem;
import edu.pkmon.capture.dto.CaptureDtos.BagResponse;
import edu.pkmon.capture.dto.CaptureDtos.CollectionSummaryResponse;
import edu.pkmon.capture.dto.CaptureDtos.DexEntry;
import edu.pkmon.capture.dto.CaptureDtos.DexResponse;
import edu.pkmon.capture.port.SpeciesCatalog;
import edu.pkmon.capture.repository.Repositories.CaptureRecordRepository;
import edu.pkmon.capture.repository.Repositories.SpawnRepository;
import org.springframework.stereotype.Service;

import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.Set;
import java.util.TreeMap;

/**
 * 收藏口径统一（胡豪 11/30）：账号收藏记录（capture_records）是唯一数据来源，
 * summary / dex / bag 三个视图都从同一次查询派生，任何时刻三处数字互相对得上。
 *
 * <p>之前的问题：计数在多处各算一遍、字段两套命名。现在所有视图共用
 * {@link #recordsByUser(String)} 的同一份列表，派生关系如下：</p>
 * <ul>
 *   <li>summary.collectedSpeciesCount == dex.collectedSpeciesCount == 去重后物种数</li>
 *   <li>summary.captureCount == bag.captureCount == 收录记录总数</li>
 *   <li>Σ dex.entry.captureCount == bag.captureCount</li>
 * </ul>
 * 今后若要引入其他计数来源，必须先保证与本来源一致，否则视为口径缺陷。
 */
@Service
public class CollectionService {

    private final SpawnRepository spawns;
    private final CaptureRecordRepository records;
    private final SpeciesCatalog species;

    public CollectionService(SpawnRepository spawns, CaptureRecordRepository records,
                             SpeciesCatalog species) {
        this.spawns = spawns;
        this.records = records;
        this.species = species;
    }

    public CollectionSummaryResponse summary(String userId) {
        List<CaptureRecord> captured = recordsByUser(userId);
        Set<String> speciesIds = speciesIdsOf(captured).keySet();
        return new CollectionSummaryResponse(speciesIds.size(), species.totalSpeciesCount(),
                captured.size());
    }

    /** 图鉴：按物种聚合的收录视图，与 summary 同源。 */
    public DexResponse dex(String userId) {
        Map<String, Integer> captureCountBySpecies = new TreeMap<>(speciesIdsOf(recordsByUser(userId)));
        List<DexEntry> entries = new ArrayList<>();
        for (Map.Entry<String, Integer> entry : captureCountBySpecies.entrySet()) {
            entries.add(new DexEntry(entry.getKey(), nameOf(entry.getKey()), entry.getValue()));
        }
        return new DexResponse(entries.size(), species.totalSpeciesCount(), entries);
    }

    /** 背包：逐条收录记录的明细视图，与 summary 同源。 */
    public BagResponse bag(String userId) {
        List<CaptureRecord> captured = recordsByUser(userId);
        List<BagItem> items = new ArrayList<>(captured.size());
        for (CaptureRecord record : captured) {
            String speciesId = spawns.findById(record.spawnId()).map(Spawn::speciesId).orElse(null);
            items.add(new BagItem(record.captureRecordId(), record.spawnId(), speciesId,
                    speciesId == null ? "未知" : nameOf(speciesId), record.capturedAt()));
        }
        return new BagResponse(captured.size(), items);
    }

    /** 唯一数据来源：账号的收藏记录列表。 */
    private List<CaptureRecord> recordsByUser(String userId) {
        return records.findByUser(userId);
    }

    /** 物种 → 收录次数；顺序保持首次收录先后。 */
    private Map<String, Integer> speciesIdsOf(List<CaptureRecord> captured) {
        Map<String, Integer> counts = new LinkedHashMap<>();
        for (CaptureRecord record : captured) {
            spawns.findById(record.spawnId()).map(Spawn::speciesId)
                    .ifPresent(speciesId -> counts.merge(speciesId, 1, Integer::sum));
        }
        return counts;
    }

    private String nameOf(String speciesId) {
        return species.nameOf(speciesId).orElse(speciesId);
    }
}
