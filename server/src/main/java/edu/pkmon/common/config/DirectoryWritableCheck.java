package edu.pkmon.common.config;

import java.io.IOException;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.Optional;

/**
 * 目录可写性探测（胡豪，11/28 启动自检）。
 *
 * <p>演示包的 data 目录若继承了拒绝写入的权限规则，H2 会以只读打开，
 * 注册/登录只会在业务层报 50301，现场看不出是权限问题。本类用
 * 「写入临时文件再删除」的最小探测统一暴露该问题。</p>
 *
 * <p>纯函数式设计：返回错误描述（含绝对路径）而不是抛异常，便于单独单测。</p>
 */
public final class DirectoryWritableCheck {

    private DirectoryWritableCheck() {
    }

    /**
     * 探测目录是否可写：尝试建临时文件并删除。
     *
     * @param dir 待探测目录（不存在时先尝试创建）
     * @return 可写时为 empty；不可写时为含绝对路径与原因的中文描述
     */
    public static Optional<String> verifyWritable(Path dir) {
        Path absolute = dir.toAbsolutePath();
        try {
            Files.createDirectories(absolute);
            Path probe = Files.createTempFile(absolute, "pkmon-startup-check", ".tmp");
            try {
                // createTempFile 只建空文件；真正写一次内容，模拟 H2 打库时的写入
                Files.write(probe, new byte[] {1});
            } finally {
                Files.deleteIfExists(probe);
            }
            return Optional.empty();
        } catch (IOException | SecurityException e) {
            String reason = e.getMessage() == null ? e.getClass().getSimpleName() : e.getMessage();
            return Optional.of(absolute + "（原因：" + reason + "）");
        }
    }
}
