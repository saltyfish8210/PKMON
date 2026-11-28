package edu.pkmon.common.config;

import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.boot.ApplicationArguments;
import org.springframework.boot.ApplicationRunner;
import org.springframework.core.Ordered;
import org.springframework.core.env.Environment;

import javax.sql.DataSource;
import java.nio.file.Path;
import java.nio.file.Paths;
import java.sql.Connection;
import java.util.Optional;

/**
 * 启动自检（胡豪，11/28，最高优先）：在 Tomcat 就绪前检查 data 目录与临时目录可写。
 *
 * <p>背景：演示包的 data 目录若继承拒绝写入的权限规则，H2 以只读打开，
 * 注册/登录报 50301「认证服务暂不可用」，现场无法定位。本检查在启动阶段
 * 直接给出中文修复指引；不可写时中止启动，绝不让服务带着坏环境起来。</p>
 *
 * <p>检查顺序在 {@link StartupCheckRunner}（数据源与迁移核对）之前，
 * 保证「[启动检查]」是日志第一屏。</p>
 */
public class StartupPreflightRunner implements ApplicationRunner, Ordered {

    private static final Logger log = LoggerFactory.getLogger(StartupPreflightRunner.class);

    /** 可用属性 pkmon.startup.data-dir 显式指定数据目录；默认从数据源 URL 推导，再退回 ./data。 */
    static final String DATA_DIR_PROPERTY = "pkmon.startup.data-dir";

    private final Environment environment;
    private final DataSource dataSource;

    public StartupPreflightRunner(Environment environment, DataSource dataSource) {
        this.environment = environment;
        this.dataSource = dataSource;
    }

    @Override
    public int getOrder() {
        return Ordered.HIGHEST_PRECEDENCE;
    }

    @Override
    public void run(ApplicationArguments args) {
        Path dataDir = resolveDataDir();
        Optional<String> dataError = DirectoryWritableCheck.verifyWritable(dataDir);
        Optional<String> tmpError = DirectoryWritableCheck
                .verifyWritable(Paths.get(System.getProperty("java.io.tmpdir")));

        if (dataError.isEmpty() && tmpError.isEmpty()) {
            log.info("[启动检查] data 可写=true tmp 可写=true (data={})", dataDir.toAbsolutePath());
            return;
        }

        dataError.ifPresent(error -> {
            System.err.println("[启动检查失败] 数据目录不可写：" + error);
            System.err.println("修复：在该目录执行 icacls . /grant \"%USERNAME%\":(OI)(CI)F /T /C  后重启");
            log.error("[启动检查失败] 数据目录不可写：{}", error);
        });
        tmpError.ifPresent(error -> {
            System.err.println("[启动检查失败] 临时目录不可写：" + error);
            System.err.println("修复：加 JVM 参数 -Djava.io.tmpdir=<可写目录> 后重启");
            log.error("[启动检查失败] 临时目录不可写：{}", error);
        });
        throw new IllegalStateException("启动自检未通过：目录不可写，服务拒绝启动（见上方中文修复指引）");
    }

    /**
     * 数据目录来源优先级：显式属性 &gt; H2 文件库 URL 中的目录 &gt; 默认 ./data。
     * 内存库（默认 profile）不影响磁盘，但仍检查 ./data，保持三个 profile 行为一致。
     */
    private Path resolveDataDir() {
        String configured = environment.getProperty(DATA_DIR_PROPERTY);
        if (configured != null && !configured.isBlank()) {
            return Paths.get(configured.trim());
        }
        try (Connection connection = dataSource.getConnection()) {
            String url = connection.getMetaData().getURL();
            if (url != null && url.startsWith("jdbc:h2:file:")) {
                String file = url.substring("jdbc:h2:file:".length());
                int semicolon = file.indexOf(';');
                if (semicolon >= 0) {
                    file = file.substring(0, semicolon);
                }
                Path parent = Paths.get(file).toAbsolutePath().getParent();
                if (parent != null) {
                    return parent;
                }
            }
        } catch (Exception ignore) {
            // 数据源不可用不是本检查的职责（StartupCheckRunner 会 fail-fast），按默认目录继续
        }
        return Paths.get("data");
    }
}
