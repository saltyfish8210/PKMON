# PKMon 部署说明与数据库设计（胡豪，12-20）

适用版本：v1.0-final（`edu.pkmon:pkmon-server:0.1.0`，Spring Boot 3.5.7）

## 一、环境要求

| 项 | 要求 | 说明 |
|---|---|---|
| JDK | 17 或更高 | 运行 jar / war 均需；演示包 `dist/pkmon-demo-vNN/` 自带 `runtime/`，可免装 |
| Maven | 3.9+（构建时） | 仓库自带 `server/mvnw.cmd`，没装 Maven 也能构建 |
| Tomcat | 10.x（仅 war 部署） | Jakarta EE 9+ 容器；jar 方式不需要 |
| 浏览器 | Chrome / Edge | 网页客户端由后端静态托管 |

## 二、启动方式

### 1. 演示 jar（默认方式）

```powershell
java -jar server\target\pkmon-server-0.1.0.jar
```

一键打包出可分发目录（构建 → 复制 → 打包 → SHA256 → 冒烟）：

```powershell
powershell -ExecutionPolicy Bypass -File .\scripts\demo_pack.ps1 -Version vNN
```

产物 `dist/pkmon-demo-vNN/` 内含 `pkmon-demo.jar`、`runtime/`（本机 JDK）与 `启动演示.cmd`，
双击 cmd 即启动。打包结束会打印 jar 的 SHA256 用于交付核对。

### 2. war 部署（三行命令）

```powershell
cd server
mvn -B -DskipTests -Pwar package            # 在 jar 之外另出 target/pkmon-server-0.1.0.war
copy target\pkmon-server-0.1.0.war "%CATALINA_HOME%\webapps\pkmon.war" && "%CATALINA_HOME%\bin\startup.bat"
```

war 经 `war` profile 用 maven-war-plugin 构建：类与资源进 `WEB-INF/classes`，运行期依赖进
`WEB-INF/lib`，并剔除 `tomcat-embed-*`（由外部容器提供）。主类继承
`SpringBootServletInitializer`，jar 直跑与 war 部署共用同一入口。
部署后访问 `http://<主机>:8080/pkmon/`（上下文根 = war 文件名）。

### 3. dev profile（重启后数据保留）

```powershell
java -jar server\target\pkmon-server-0.1.0.jar --spring.profiles.active=dev
```

## 三、端口与监听

| 项 | 值 | 配置位置 |
|---|---|---|
| 端口 | `4180` | `application.properties` → `server.port`，可用 `--server.port=` 覆盖 |
| 监听地址 | `127.0.0.1`（仅本机） | `server.address`；真机演示用 `--server.address=0.0.0.0` |
| 健康检查 | `GET /test/hello` 返回 `hello world` | — |
| 冒烟口径 | `GET /` 返回 200；缺参登录 `POST /api/v1/auth/login {}` 返回 `code=40001` | 与 `scripts/demo_pack.ps1` 一致 |

war 部署时端口与监听地址由 Tomcat 的 `conf/server.xml` 决定（默认 8080），不再读
`server.port` / `server.address`。

## 四、数据目录与离线资源

| 路径 | 内容 | 是否入库 |
|---|---|---|
| 默认（无 profile） | H2 内存库 `jdbc:h2:mem:pkmon`，不写磁盘，重启清空 | — |
| `server/data/` | dev profile 的 H2 文件库 `pkmon-dev.mv.db` | 否（`.gitignore`） |
| `tiles/` | 离线瓦片，断网后校园范围地图仍有图 | 是 |
| `server/src/main/resources/static/` | 前端构建产物（打包时复制） | 否（只留 `.gitkeep`） |
| `server/src/main/resources/db/migration/` | Flyway 迁移 V1–V8，启动时自动执行 | 是 |

数据库口令从环境变量 `PKMON_DB_PASSWORD` 读取（默认空）；真实坐标属敏感数据，只入库不进日志。

## 五、数据库设计：8 张核心表与关系

V1 迁移建立的 8 张核心表（ID 均为 UUID `VARCHAR(36)`，时间为 UTC `TIMESTAMP WITH TIME ZONE`）：

| 表 | 用途 | 关键约束 |
|---|---|---|
| `users` | 账号 | `username` 唯一；只存 BCrypt 散列 |
| `auth_sessions` | 登录会话 | FK→`users`；`token_digest` 唯一，只存摘要 |
| `species` | 精灵种类/图鉴 | `business_key` 唯一 |
| `questions` | 题库 | FK→`species`；`business_key` 唯一；正确选项不下发客户端 |
| `spawns` | 遭遇（精灵出现） | FK→`users`、`species` |
| `challenges` | 挑战（一次出题） | FK→`spawns`、`questions`；`spawn_id` 唯一（一次遭遇一个进行中挑战） |
| `answer_attempts` | 作答记录 | FK→`challenges`；`request_id` 唯一（幂等防重试重复计分） |
| `capture_records` | 收录/捕获记录 | FK→`users`、`species`、`spawns`、`challenges`；`(user_id, spawn_id)` 唯一防重复发奖 |

关系主线：

```text
users 1─n auth_sessions
users 1─n spawns n─1 species 1─n questions
spawns 1─1 challenges 1─n answer_attempts
users + spawns + challenges ─→ capture_records（每次成功捕获一行）
```

后续增量迁移（不改写已应用迁移）：

| 迁移 | 表 | 说明 |
|---|---|---|
| V2 | `regions`、`study_tasks`、`location_samples` | 自习驻留：区域 → 任务 → 位置样本链 |
| V7 | `region_events` | 驻留 ENTER/EXIT 事件，FK→`study_tasks` |
| V3/V4/V5/V6/V8 | （种子/订正，无新表） | 图鉴与校园区域种子数据、遗留区域中心订正 |

## 六、故障演示配合（彩排用）

- **断网**：前端瓦片走 `tiles/` 本地目录，断网后校园范围内地图仍有图（验收：两张截图）。
- **只读目录**：默认内存库不依赖可写目录，可正常起服务演示只读场景；dev 文件库目录只读时
  启动会在迁移阶段报错，属预期，演示时切回默认 profile 即可。
