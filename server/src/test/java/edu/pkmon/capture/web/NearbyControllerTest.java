package edu.pkmon.capture.web;

import edu.pkmon.capture.domain.CaptureRecord;
import edu.pkmon.capture.domain.Spawn;
import edu.pkmon.capture.domain.SpawnSourceType;
import edu.pkmon.capture.port.FixtureCatalog;
import edu.pkmon.capture.repository.memory.InMemoryCaptureRecordRepository;
import edu.pkmon.capture.repository.memory.InMemorySpawnRepository;
import edu.pkmon.capture.web.NearbyController.Marker;
import edu.pkmon.study.domain.Geo;
import edu.pkmon.study.domain.Region;
import edu.pkmon.study.repository.InMemoryTaskRepository;
import org.junit.jupiter.api.Test;

import java.time.Clock;
import java.time.Instant;
import java.time.ZoneOffset;
import java.util.List;
import java.util.Map;
import java.util.stream.IntStream;

import static org.junit.jupiter.api.Assertions.*;

class NearbyControllerTest {
    private final Clock clock = Clock.fixed(Instant.EPOCH, ZoneOffset.UTC);
    private final InMemorySpawnRepository spawns = new InMemorySpawnRepository();
    private final InMemoryCaptureRecordRepository records = new InMemoryCaptureRecordRepository();
    private final InMemoryTaskRepository tasks = new InMemoryTaskRepository();
    private final NearbyController nearby = new NearbyController(() -> "owner", spawns, records,
            tasks, new FixtureCatalog(), clock);

    private void add(String id, double meters) {
        tasks.setRegion(new Region(id, Geo.latitudeOffset(0, meters), 0, 80, 100, true, "GCJ02"));
        spawns.save(new Spawn(id, "owner", id, "study_spirit", SpawnSourceType.DEV_SIMULATED,
                clock.instant().plusSeconds(60)));
    }

    private List<Marker> items(double radius) {
        var data = (Map<?, ?>) nearby.nearby(0, 0, radius).data();
        return ((List<?>) data.get("items")).stream().map(Marker.class::cast).toList();
    }

    @Test void clampsNonnegativeRadiiAndFiltersBeforeRounding() {
        add("edge", 50);
        add("outside", 50.2);
        for (double radius : new double[]{0, 1, 49.9, 50}) {
            var markers = items(radius);
            assertEquals(List.of("edge"), markers.stream().map(Marker::spawnId).toList());
            assertEquals("study_spirit", markers.get(0).iconKey());
            assertEquals(50, markers.get(0).distanceMeters());
        }
        assertEquals(2, items(51).size());
        assertEquals(2, items(20000).size());
        for (double invalid : new double[]{-1, 20001, Double.NaN, Double.POSITIVE_INFINITY}) {
            assertThrows(IllegalArgumentException.class, () -> items(invalid));
        }
    }

    @Test void returnsClosestTwentyAfterFilteringAndBreaksExactTiesById() {
        add("captured", 0);
        records.save(new CaptureRecord("record", "owner", "captured", "challenge", clock.instant()));
        for (int meters = 25; meters > 2; meters--) add("spawn-" + meters, meters);
        add("tie-b", 2.2);
        add("tie-a", 2.2);
        add("nearest", 2.1);
        var result = items(50);
        assertEquals(20, result.size());
        assertEquals(List.of("nearest", "tie-a", "tie-b"), result.stream().limit(3).map(Marker::spawnId).toList());
        assertEquals(IntStream.rangeClosed(3, 19).mapToObj(distance -> "spawn-" + distance).toList(),
                result.stream().skip(3).map(Marker::spawnId).toList());
    }
}
