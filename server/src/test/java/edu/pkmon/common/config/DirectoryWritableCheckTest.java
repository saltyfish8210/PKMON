package edu.pkmon.common.config;

import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.io.TempDir;

import java.nio.file.Files;
import java.nio.file.Path;
import java.util.Optional;

import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertTrue;

/**
 * 启动自检的目录探测单测（胡豪 11/28）。
 * 关键场景：目录可写通过；Windows 只读目录给出含绝对路径的中文失败描述。
 */
class DirectoryWritableCheckTest {

    @TempDir
    Path tempDir;

    @Test
    @DisplayName("可写目录探测通过，且探测文件已清理")
    void writableDirectoryPasses() {
        Optional<String> error = DirectoryWritableCheck.verifyWritable(tempDir);
        assertFalse(error.isPresent());
        // 探测用的临时文件不应留下
        try (var files = Files.list(tempDir)) {
            assertTrue(files.findFirst().isEmpty(), "探测后目录应为空");
        } catch (Exception e) {
            throw new IllegalStateException(e);
        }
    }

    @Test
    @DisplayName("不存在的目录会先创建再探测，结果为可写")
    void missingDirectoryIsCreated() {
        Path nested = tempDir.resolve("a/b/data");
        Optional<String> error = DirectoryWritableCheck.verifyWritable(nested);
        assertFalse(error.isPresent());
        assertTrue(Files.isDirectory(nested));
    }

    @Test
    @DisplayName("路径被同名文件占用时探测失败，提示含绝对路径与原因")
    void blockedPathFailsWithAbsolutePath() throws Exception {
        // Windows 上目录只读属性不阻止建文件；用「目标路径已是普通文件」构造稳定的写失败
        Path blocker = Files.createFile(tempDir.resolve("data"));
        Optional<String> error = DirectoryWritableCheck.verifyWritable(blocker);
        assertTrue(error.isPresent(), "被文件占用的目录路径必须探测失败");
        String message = error.get();
        assertTrue(message.contains(blocker.toAbsolutePath().toString()),
                "提示必须包含绝对路径: " + message);
        assertTrue(message.contains("原因"), "提示必须包含原因: " + message);
    }

    @Test
    @DisplayName("探测在写入内容后删除临时文件，不留下垃圾")
    void probeCleansUp() throws Exception {
        assertTrue(DirectoryWritableCheck.verifyWritable(tempDir).isEmpty());
        try (var files = Files.list(tempDir)) {
            assertTrue(files.findFirst().isEmpty(), "探测后目录应为空");
        }
    }
}
