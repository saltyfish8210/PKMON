package edu.pkmon.common;

import com.fasterxml.jackson.databind.ObjectMapper;
import edu.pkmon.capture.port.FixtureCatalog;
import edu.pkmon.demo.PkmonApplication;
import java.util.HashSet;
import java.util.List;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.jdbc.core.JdbcTemplate;
import static org.junit.jupiter.api.Assertions.*;

@SpringBootTest(classes = PkmonApplication.class)
class Stage4CatalogTest {
    @Autowired JdbcTemplate db;
    @Autowired FixtureCatalog catalog;

    @Test void everyQuestionHasADistinctPromptAndOneValidAnswer() throws Exception {
        try (var input = getClass().getResourceAsStream("/catalog/stage4.json")) {
            var data = new ObjectMapper().readValue(input, FixtureCatalog.Catalog.class);
            var ids = new HashSet<String>();
            var prompts = new HashSet<String>();
            assertEquals(30, data.questions().size());
            for (var question : data.questions()) {
                String id = question.questionId();
                assertTrue(ids.add(id), id);
                assertFalse(question.questionText().isBlank(), id);
                assertTrue(prompts.add(question.questionText().strip()), id);
                assertEquals(List.of("A", "B", "C"), question.options().stream().map(option -> option.optionId()).toList(), id);
                var texts = question.options().stream().map(option -> option.text().strip()).toList();
                assertFalse(texts.contains(""), id);
                assertEquals(3, new HashSet<>(texts).size(), id);
                assertTrue(question.hasOption(question.correctOptionId()), id);
            }
        }
    }

    @Test void everyMigratedRowMatchesTheRuntimeCatalog() throws Exception {
        var mapper = new ObjectMapper();
        assertEquals(8, catalog.totalSpeciesCount());
        assertEquals(8, new HashSet<>(catalog.allSpeciesIds()).size());
        assertEquals(8, db.queryForObject("select count(*) from species", Integer.class));
        assertEquals(30, db.queryForObject("select count(*) from questions", Integer.class));
        for (String id : catalog.allSpeciesIds()) {
            var species = catalog.details(id).orElseThrow();
            var row = db.queryForMap("select * from species where species_id=?", id);
            assertEquals(species.catalogNumber(), row.get("catalog_number"));
            assertEquals(species.name(), row.get("name"));
            assertEquals(species.description(), row.get("description"));
            assertEquals(id, species.imageKey());
            assertEquals(species.imageKey(), row.get("image_key"));
            assertTrue(db.queryForObject("select count(*) from questions where species_id=?", Integer.class, id) >= 3);
        }
        for (var row : db.queryForList("select * from questions")) {
            var question = catalog.findById((String)row.get("question_id")).orElseThrow();
            assertEquals(question.speciesId(), row.get("species_id"));
            assertEquals(question.questionText(), row.get("question_text"));
            assertEquals(question.correctOptionId(), row.get("correct_option_id"));
            assertEquals(mapper.valueToTree(question.options()), mapper.readTree((String)row.get("options_json")));
        }
    }
}
