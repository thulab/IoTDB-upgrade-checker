# TimechoDB 升级校验脚本说明

TimechoDB 升级校验工具，支持以下场景：

- `1.3.x.x -> 2.0.x.x`
- `2.0.x.x -> 2.0.x.x`

工具主要用于在 Linux 环境中自动完成以下流程：

1. 导入备份 `data`
2. 导入 `activation/` 和 `.env`
3. 启动目标版本 TimechoDB
4. 执行校验 SQL
5. 输出结构化校验报告

## 快速开始

### 1. 准备配置

跨版本升级：

```bash
cp upgrade-1.3-to-2.0.x.x.conf my-upgrade.conf
```

同版本升级：

```bash
cp upgrade-2.0-to-2.0.x.x.conf my-upgrade.conf
```

修改以下关键参数：

- `TARGET_HOME`
- `DATA_BACKUP_DIR`
- `ACTIVATION_BACKUP_DIR`
- `TARGET_PASSWORD`

### 2. 执行脚本

跨版本升级：

```bash
./run-1.3x-upgrade-to-2.0.x.x.sh --config ./my-upgrade.conf
```

同版本升级：

```bash
./run-2.0x-upgrade-to-2.0.x.x.sh --config ./my-upgrade.conf
```

### 3. 查看结果

输出目录默认生成在当前执行目录下，重点关注：

- `summary.txt`
- `summary.csv`
- `report.json`
- `value_compare.tsv`

## 主要功能

- 支持跨版本升级校验和同版本升级校验
- 支持导入完整 `data` 目录
- 支持导入 `activation/` 和 `.env`
- 启动前自动执行自检
- 自动判断 `ConfigNode` 和 `DataNode` 是否为 `RUNNING`
- 自动校验激活状态是否为 `ACTIVATED`
- 支持固定基线结果比对
- 支持 `report.json`、`summary.txt`、`summary.csv` 三种结果输出
- 支持打包交付脚本 `package.sh`

## 目录结构说明

```text
version_upgrade/
|-- invoke-upgrade-verify.sh
|-- run-1.3x-upgrade-to-2.0.x.x.sh
|-- run-2.0x-upgrade-to-2.0.x.x.sh
|-- run-1.3x-upgrade-to-v2.0.9.4.sh
|-- run-2.0x-upgrade-to-v2.0.9.4.sh
|-- upgrade.conf
|-- upgrade-1.3-to-2.0.x.x.conf
|-- upgrade-2.0-to-2.0.x.x.conf
|-- validation-1.3-to-2.0.x.x.sql
|-- validation-2.0-to-2.0.x.x.sql
|-- expected-1.3-to-2.0.x.x.tsv
|-- expected-2.0-to-2.0.x.x.tsv
|-- package.sh
`-- README.md
```

说明：

- `invoke-upgrade-verify.sh` 是主脚本
- `run-*.sh` 是不同场景的快捷入口
- `upgrade*.conf` 是配置文件
- `validation*.sql` 是校验 SQL
- `expected*.tsv` 是期望结果
- `package.sh` 用于打包交付
- `.ps1` 文件用于 Windows PowerShell 环境
- Linux 环境优先使用 `.sh`

## 1. 脚本用途

这套脚本用于在 Linux 环境执行 TimechoDB 升级后的自动校验。

当前校验方式不是“启动旧版本后做对比”，而是：

1. 将你准备好的 `data` 备份目录整体复制到目标新版本目录中
2. 将激活文件备份目录中的 `activation/` 和 `.env` 复制到目标新版本目录中
3. 启动目标新版本 TimechoDB
4. 用 CLI 执行预定义 SQL
5. 将查询结果与固定基线值比对

也就是说，当前脚本比对的是：

- 目标新版本的实际查询结果
- 预先定义好的期望结果

不是比对旧版本运行结果。

## 2. 支持的升级场景

### 2.1 跨版本升级

场景：

- `1.3.x.x -> 2.0.x.x`

入口脚本：

```bash
./run-1.3x-upgrade-to-2.0.x.x.sh
```

默认配置文件：

```bash
./upgrade-1.3-to-2.0.x.x.conf
```

### 2.2 同版本升级

场景：

- `2.0.x.x -> 2.0.x.x`

入口脚本：

```bash
./run-2.0x-upgrade-to-2.0.x.x.sh
```

默认配置文件：

```bash
./upgrade-2.0-to-2.0.x.x.conf
```

## 3. 目录文件说明

- `invoke-upgrade-verify.sh`
  Linux 主执行脚本
- `run-1.3x-upgrade-to-2.0.x.x.sh`
  跨版本升级快捷入口
- `run-2.0x-upgrade-to-2.0.x.x.sh`
  同版本升级快捷入口
- `run-1.3x-upgrade-to-v2.0.9.4.sh`
  老命名兼容入口
- `run-2.0x-upgrade-to-v2.0.9.4.sh`
  老命名兼容入口
- `upgrade.conf`
  通用配置模板
- `upgrade-1.3-to-2.0.x.x.conf`
  跨版本升级示例配置
- `upgrade-2.0-to-2.0.x.x.conf`
  同版本升级示例配置
- `validation-1.3-to-2.0.x.x.sql`
  跨版本升级校验 SQL
- `validation-2.0-to-2.0.x.x.sql`
  同版本升级校验 SQL
- `expected-1.3-to-2.0.x.x.tsv`
  跨版本升级期望结果
- `expected-2.0-to-2.0.x.x.tsv`
  同版本升级期望结果
- `package.sh`
  Linux 交付包打包脚本

说明：

- 目录中还保留了 `.ps1` 文件，它们用于 Windows PowerShell
- Linux 环境请优先使用 `.sh` 脚本

## 4. 执行前准备

执行前请准备以下内容：

### 4.1 data 备份目录

示例：

```bash
/backup/data
```

要求：

- 这里应当是完整的 `data` 目录本身
- 脚本会将该目录整体复制为目标版本下的 `data`

### 4.2 激活文件备份目录

示例：

```bash
/backup/license
|-- activation
`-- .env
```

要求：

- 目录下必须包含 `activation/`
- 目录下必须包含隐藏文件 `.env`

脚本会执行：

- `/backup/license/activation -> <TARGET_HOME>/activation`
- `/backup/license/.env -> <TARGET_HOME>/.env`

### 4.3 JDK 环境

脚本要求提前设置 `JAVA_HOME`，例如：

```bash
export JAVA_HOME=/path/to/jdk
```

## 5. 配置文件说明

脚本支持通过配置文件读取参数：

```bash
--config <path>
```

或者：

```bash
-c <path>
```

说明：

- 命令行参数优先级高于配置文件
- 配置文件中的相对路径，按配置文件所在目录解析

关键配置项如下：

```bash
TARGET_HOME=
DATA_BACKUP_DIR=
ACTIVATION_BACKUP_DIR=
TARGET_HOST=
TARGET_PORT=
TARGET_USER=
TARGET_PASSWORD=
SQL_DIALECT=
VALIDATION_SQL_FILE=
EXPECTED_VALUES_FILE=
STARTUP_TIMEOUT_SEC=
SHUTDOWN_TIMEOUT_SEC=
OUTPUT_ROOT=
KEEP_TARGET_RUNNING=
```

各参数含义：

- `TARGET_HOME`
  目标新版本 TimechoDB 安装目录
- `DATA_BACKUP_DIR`
  备份 `data` 目录路径
- `ACTIVATION_BACKUP_DIR`
  激活文件备份目录路径，目录中必须包含 `activation/` 和 `.env`
- `TARGET_HOST`
  CLI 连接地址，默认 `127.0.0.1`
- `TARGET_PORT`
  CLI 连接端口，默认 `6667`
- `TARGET_USER`
  CLI 登录用户名
- `TARGET_PASSWORD`
  CLI 登录密码
- `SQL_DIALECT`
  CLI 输出风格，支持 `tree` 或 `table`
- `VALIDATION_SQL_FILE`
  校验 SQL 文件路径
- `EXPECTED_VALUES_FILE`
  期望结果文件路径
- `STARTUP_TIMEOUT_SEC`
  启动等待超时时间
- `SHUTDOWN_TIMEOUT_SEC`
  停止等待超时时间
- `OUTPUT_ROOT`
  输出目录根路径
- `KEEP_TARGET_RUNNING`
  是否在校验结束后保持目标实例运行，`true` 或 `false`

### 5.1 TARGET_HOME 示例

配置文件里默认写的是通用占位路径：

```bash
/opt/timechodb/2.0.x.x/timechodb-2.0.x.x-bin
```

你需要按实际版本改成真实目录，例如：

```bash
/data/timecoDB/2.0.9.4/timechodb-2.0.9.4-bin
```

或者：

```bash
/opt/timechodb/V2.0.10.1/timechodb-2.0.10.1-bin
```

### 5.2 VALIDATION_SQL_FILE 和 EXPECTED_VALUES_FILE 怎么填写

这两个参数是成对使用的：

- `VALIDATION_SQL_FILE`
  存放需要执行的 SQL，一行一条
- `EXPECTED_VALUES_FILE`
  存放每条 SQL 的期望结果，格式为 `SQL<TAB>期望值`

跨版本默认配置：

```bash
VALIDATION_SQL_FILE=./validation-1.3-to-2.0.x.x.sql
EXPECTED_VALUES_FILE=./expected-1.3-to-2.0.x.x.tsv
```

同版本默认配置：

```bash
VALIDATION_SQL_FILE=./validation-2.0-to-2.0.x.x.sql
EXPECTED_VALUES_FILE=./expected-2.0-to-2.0.x.x.tsv
```

如果你不改校验规则，直接使用默认值即可。

### 5.3 如果需要修改 SQL

脚本支持你自行修改校验 SQL，但必须同时修改以下两个文件：

- `validation-*.sql`
  一行一条 SQL
- `expected-*.tsv`
  每条 SQL 对应一行期望值

说明：

- 当前脚本已经按 SQL 文本精确匹配期望值
- 不再依赖“第几条 SQL 对应第几行期望值”的旧逻辑
- 因此你可以调整 SQL 顺序，也可以增加或删除 SQL
- 当前支持两种写法：
  `SQL<TAB>期望值`
  或
  `SQL; 期望值`

修改步骤：

1. 先修改 `validation-*.sql`
2. 再修改对应的 `expected-*.tsv`
3. 确保 `expected-*.tsv` 中的 SQL 文本和 `validation-*.sql` 中完全一致
4. 重新执行脚本

例如，跨版本场景如果改成：

```sql
show cluster;
show activation;
count databases;
count devices root.test.g_0.**;
select count(s_0) from root.test.g_0.d_0;
```

则对应的 `expected-1.3-to-2.0.x.x.tsv` 可以写成：

```text
show cluster;	ConfigNode=RUNNING;DataNode=RUNNING
show activation;	ACTIVATED
count databases;	3
count devices root.test.g_0.**;	20
select count(s_0) from root.test.g_0.d_0;	1000000
```

注意事项：

- SQL 文本必须尽量保持完全一致
- 建议保留分号
- `expected-*.tsv` 中优先建议使用制表符分隔 SQL 和期望值
- 如果不用制表符，也可以写成 `SQL; 期望值`
- `show cluster;` 的期望值当前应写为：
  `ConfigNode=RUNNING;DataNode=RUNNING`
- `show activation;` 的期望值当前应写为：
  `ACTIVATED`
- 普通查询 SQL 默认取结果表“最后一行最后一列”作为实际值
- 如果你新增的是特殊 SQL，且取值规则不是“最后一行最后一列”，则需要同步修改脚本解析逻辑

## 6. 当前固定基线

### 6.1 跨版本升级固定基线

适用场景：

- `1.3.x.x -> 2.0.x.x`

CLI 登录方式参考：

```bash
./sbin/start-cli.sh -u root -pw root
```

校验 SQL：

```sql
count databases;
count devices root.test.g_0.**;
select count(s_0) from root.test.g_0.d_0;
show activation;
```

期望结果：

- `count databases;` => `2`
- `count devices root.test.g_0.**;` => `20`
- `select count(s_0) from root.test.g_0.d_0;` => `100000`
- `show activation;` => `ACTIVATED`

### 6.2 同版本升级固定基线

适用场景：

- `2.0.x.x -> 2.0.x.x`

CLI 登录方式参考：

```bash
./sbin/start-cli.sh -sql_dialect table -u root -pw TimechoDB@2021
```

校验 SQL：

```sql
select count(*) from test_g_0.table_0;
show activation;
```

期望结果：

- `select count(*) from test_g_0.table_0;` => `100000000`
- `show activation;` => `ACTIVATED`

## 7. 启动成功判定规则

脚本启动 TimechoDB 后，会通过 CLI 执行：

```sql
show cluster;
```

只有当结果中同时满足以下条件，才认为启动成功：

- `ConfigNode` 对应的 `Status` 为 `Running`
- `DataNode` 对应的 `Status` 为 `Running`

## 8. 激活状态判定规则

脚本执行：

```sql
show activation;
```

然后会在结果中查找：

- `LicenseInfo = Status`

并校验其 `Usage` 列的值必须为：

```text
ACTIVATED
```

## 9. 无 nc/python3 的兼容说明

如果 Linux 环境中没有 `nc`，也没有 `python3`，脚本仍然可以运行。

当前逻辑如下：

- 如果有 `nc`，优先用 `nc` 做端口探测
- 如果支持 `bash /dev/tcp`，则用 `/dev/tcp`
- 如果有 `python3`，则用 `python3` 做端口探测
- 如果以上都没有，脚本会退化为直接用 CLI 重试判断服务是否启动/停止

因此不会再因为缺少 `nc` 或 `python3` 而持续刷报错。

## 10. 脚本执行流程

主流程如下：

1. 执行前自检
2. 准备输出目录
3. 停止目标实例
4. 备份目标版本当前 `data` 目录
5. 将备份 `data` 目录复制到目标版本中
6. 备份目标版本当前 `activation/` 和 `.env`
7. 将备份激活文件复制到目标版本中
8. 启动目标实例
9. 用 `show cluster;` 判断实例是否成功启动
10. 执行校验 SQL
11. 比对查询结果和固定基线
12. 生成报告

说明：

- 如果目标目录已有 `data`，会先重命名为 `data_backup_时间戳`
- 如果目标目录已有 `activation/`，会先重命名为 `activation_backup_时间戳`
- 如果目标目录已有 `.env`，会先重命名为 `.env.backup_时间戳`

## 11. 执行前自检

脚本在真正停止实例、覆盖 `data`、覆盖 `activation` 之前，会先执行一轮自检。

自检项包括：

- `TARGET_HOME` 是否存在
- `start-standalone.sh` 是否存在且可执行
- `start-cli.sh` 是否存在且可执行
- `stop-standalone.sh` 是否存在且可执行
- 目标目录父路径是否存在
- `DATA_BACKUP_DIR` 是否存在
- `ACTIVATION_BACKUP_DIR` 是否存在
- `activation/` 是否存在
- `.env` 是否存在
- `VALIDATION_SQL_FILE` 是否存在
- `EXPECTED_VALUES_FILE` 是否存在
- `JAVA_HOME` 是否存在
- `TARGET_PASSWORD` 是否已配置

说明：

- `stop-standalone.sh` 缺失时只告警，不会直接失败
- `TARGET_PASSWORD` 为空时只告警，不会直接失败
- 其他关键项缺失时会直接终止执行

自检通过时，会看到类似输出：

```text
Running preflight checks...
[OK] TARGET_HOME exists: /data/timecoDB/2.0.9.4/timechodb-2.0.9.4-bin
[OK] Start script found: /data/timecoDB/2.0.9.4/timechodb-2.0.9.4-bin/sbin/start-standalone.sh
[OK] CLI script found: /data/timecoDB/2.0.9.4/timechodb-2.0.9.4-bin/sbin/start-cli.sh
[OK] Data backup directory exists: /data/backup/timechodb/data
[OK] activation directory exists: /data/backup/timechodb/license/activation
[OK] .env file exists: /data/backup/timechodb/license/.env
Preflight checks passed.
```

自检失败时，会看到类似输出：

```text
Running preflight checks...
[FAIL] Data backup directory not found: /data/backup/timechodb/data
[FAIL] .env file not found: /data/backup/timechodb/license/.env
Preflight checks failed. Fix the above items and retry.
```

## 12. 运行方式

### 12.1 跨版本升级

直接执行：

```bash
./run-1.3x-upgrade-to-2.0.x.x.sh
```

或者显式指定配置文件：

```bash
./run-1.3x-upgrade-to-2.0.x.x.sh --config ./upgrade-1.3-to-2.0.x.x.conf
```

### 12.2 同版本升级

直接执行：

```bash
./run-2.0x-upgrade-to-2.0.x.x.sh
```

或者显式指定配置文件：

```bash
./run-2.0x-upgrade-to-2.0.x.x.sh --config ./upgrade-2.0-to-2.0.x.x.conf
```

### 12.3 直接执行主脚本

也可以直接执行主脚本：

```bash
./invoke-upgrade-verify.sh --config ./upgrade-1.3-to-2.0.x.x.conf
```

## 13. 输出结果

每次执行会生成一个输出目录，例如：

```bash
当前执行目录/<版本目录名>_<时间戳>/
```

说明：

- 当前示例配置默认使用 `OUTPUT_ROOT=.`
- `.` 表示当前执行命令时所在目录
- 如果你在 `/home/admin/upgrade` 目录执行脚本，报告就会生成到该目录下

主要文件包括：

- `report.json`
  最终结果汇总
- `summary.txt`
  便于快速查看的文本摘要
- `summary.csv`
  便于归档和批量汇总的 CSV 摘要
- `validation.sql`
  本次实际使用的校验 SQL 副本
- `expected_values.tsv`
  本次实际使用的期望值文件副本
- `target_count_raw.txt`
  所有 SQL 的原始 CLI 输出汇总
- `target_count_normalized.txt`
  归一化后的输出汇总
- `value_compare.tsv`
  每条 SQL 的期望值与实际值对比
- `sql_1_raw.txt`、`sql_2_raw.txt`
  每条 SQL 单独的原始输出
- `sql_1_normalized.txt`、`sql_2_normalized.txt`
  每条 SQL 单独的归一化输出

其中 `value_compare.tsv` 格式为：

```text
SQL内容<TAB>期望值<TAB>实际值
```

`report.json` 重点字段说明：

- `Result`
  最终结果，`PASS` 或 `FAIL`
- `FailureType`
  失败类型
- `FailedSql`
  失败对应的 SQL；如果不是 SQL 类失败，可能为空
- `Error`
  失败详情

`FailureType` 当前支持的取值：

- `PREFLIGHT_FAILED`
  执行前自检失败
- `PRECHECK_ERROR`
  启动主流程前的基础检查失败，例如 `JAVA_HOME` 未设置
- `STARTUP_TIMEOUT`
  启动超时，`show cluster;` 一直未达到就绪条件
- `SHUTDOWN_TIMEOUT`
  停止超时
- `SQL_EXECUTION_ERROR`
  SQL 执行报错
- `EXPECTED_VALUES_MISMATCH`
  校验 SQL 数量和期望值数量不一致
- `VALUE_MISMATCH`
  SQL 执行成功，但结果与期望值不一致
- `GENERAL_ERROR`
  其他未归类错误

`summary.txt` 示例：

```text
Result: FAIL
FailureType: VALUE_MISMATCH
FailedSql: count databases;
Error: Validation failed for SQL: count databases;; Expected: 2; Actual: 3
TargetHome: /data/timecoDB/2.0.9.4/timechodb-2.0.9.4-bin
OutputDir: /home/admin/version_upgrade/2.0.9.4_20260610_174138
ReportFile: /home/admin/version_upgrade/2.0.9.4_20260610_174138/report.json
ValueCompareFile: /home/admin/version_upgrade/2.0.9.4_20260610_174138/value_compare.tsv
TargetCountRawFile: /home/admin/version_upgrade/2.0.9.4_20260610_174138/target_count_raw.txt
TargetCountNormalizedFile: /home/admin/version_upgrade/2.0.9.4_20260610_174138/target_count_normalized.txt
```

`summary.csv` 说明：

- 仅包含一行结果记录
- 适合汇总多次执行结果
- 可直接用 Excel 或其他表格工具打开

`summary.csv` 列包括：

- `Result`
- `FailureType`
- `FailedSql`
- `Error`
- `TargetHome`
- `OutputDir`
- `ReportFile`
- `ValueCompareFile`
- `TargetCountRawFile`
- `TargetCountNormalizedFile`

## 14. 常见失败项

### 14.1 JAVA_HOME 未配置

报错示例：

```text
JAVA_HOME is not set.
```

处理方式：

```bash
export JAVA_HOME=/path/to/jdk
```

### 14.2 data 目录不存在

报错示例：

```text
[FAIL] Data backup directory not found: /data/backup/timechodb/data
```

处理方式：

- 检查 `DATA_BACKUP_DIR` 是否写对
- 确认该路径指向的是完整的 `data` 目录

### 14.3 activation 或 .env 缺失

报错示例：

```text
[FAIL] activation directory not found: /data/backup/timechodb/license/activation
[FAIL] .env file not found: /data/backup/timechodb/license/.env
```

处理方式：

- 检查 `ACTIVATION_BACKUP_DIR` 是否写对
- 确认目录下同时存在 `activation/` 和 `.env`

### 14.4 目标版本目录不对

报错示例：

```text
[FAIL] Start script not found or not executable: /data/timecoDB/2.0.9.4/timechodb-2.0.9.4-bin/sbin/start-standalone.sh
[FAIL] CLI script not found or not executable: /data/timecoDB/2.0.9.4/timechodb-2.0.9.4-bin/sbin/start-cli.sh
```

处理方式：

- 检查 `TARGET_HOME` 是否写到了实际的 TimechoDB 安装目录
- 确认 `sbin/start-standalone.sh` 和 `sbin/start-cli.sh` 存在
- 确认脚本具有执行权限

### 14.5 启动后长时间未就绪

现象：

- 长时间停留在启动等待阶段
- 最终出现启动超时

处理方式：

- 手工执行 `show cluster;`，确认 `ConfigNode` 和 `DataNode` 是否为 `Running`
- 检查激活文件是否复制正确
- 检查目标版本日志
- 必要时增大 `STARTUP_TIMEOUT_SEC`

### 14.6 激活状态校验失败

现象：

- `show activation;` 返回值不是 `ACTIVATED`

处理方式：

- 检查 `activation/` 和 `.env` 是否来自正确备份
- 确认复制前后的目录位置是否正确
- 启动后手工执行 `show activation;` 复核

## 15. 最短执行清单

### 15.1 跨版本升级

1. 修改 [upgrade-1.3-to-2.0.x.x.conf](D:/timecodb/version_upgrade/upgrade-1.3-to-2.0.x.x.conf)
2. 重点确认 `TARGET_HOME`、`DATA_BACKUP_DIR`、`ACTIVATION_BACKUP_DIR`、`TARGET_PASSWORD`
3. 确认 `validation-1.3-to-2.0.x.x.sql` 和 `expected-1.3-to-2.0.x.x.tsv` 存在
4. 给脚本加执行权限：

```bash
chmod +x invoke-upgrade-verify.sh run-1.3x-upgrade-to-2.0.x.x.sh
```

5. 配置 `JAVA_HOME`
6. 执行：

```bash
./run-1.3x-upgrade-to-2.0.x.x.sh --config ./upgrade-1.3-to-2.0.x.x.conf
```

7. 查看 `report.json` 和 `value_compare.tsv`

### 15.2 同版本升级

1. 修改 [upgrade-2.0-to-2.0.x.x.conf](D:/timecodb/version_upgrade/upgrade-2.0-to-2.0.x.x.conf)
2. 重点确认 `TARGET_HOME`、`DATA_BACKUP_DIR`、`ACTIVATION_BACKUP_DIR`、`TARGET_PASSWORD`
3. 确认 `validation-2.0-to-2.0.x.x.sql` 和 `expected-2.0-to-2.0.x.x.tsv` 存在
4. 给脚本加执行权限：

```bash
chmod +x invoke-upgrade-verify.sh run-2.0x-upgrade-to-2.0.x.x.sh
```

5. 配置 `JAVA_HOME`
6. 执行：

```bash
./run-2.0x-upgrade-to-2.0.x.x.sh --config ./upgrade-2.0-to-2.0.x.x.conf
```

7. 查看 `report.json` 和 `value_compare.tsv`

## 16. 建议交付方式

优先使用打包脚本生成交付包：

```bash
chmod +x package.sh
./package.sh
```

执行后会生成：

```bash
dist/version_upgrade_时间戳.tar.gz
```

如果你不想使用打包脚本，也可以手工打包整个目录：

```bash
tar -czvf version_upgrade.tar.gz version_upgrade
```

Linux 解压：

```bash
tar -xzvf version_upgrade.tar.gz
cd version_upgrade
```

然后修改对应 `.conf` 文件并执行。
