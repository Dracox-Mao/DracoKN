# Draco Star — 命令命名表

**规则**
- 全 **2 字母**（唯一例外 `nul`）
- **子音 + 母音**结构，读得出音节
- 一命令一义，按语义场分组
- 不沿用 UNIX 名字，也不用 `draco-` 前缀堆叠

## 文件系 (F)

| 命令 | 作用 | 读音 | 词源 |
|---|---|---|---|
| `hy` | 列目录 | /hy/ | hyle 物质 |
| `xi` | 输出文件 | /ksi/ | xiphos 刻印 |
| `to` | 建/触碰文件 | /to/ | touch |
| `cy` | 复制 | /cy/ | copy |
| `so` | 移动 | /so/ | sol 移行 |
| `do` | 删除 | /do/ | dominant 拔除 |
| `yo` | 建目录 | /yo/ | yoma 生出 |
| `ni` | 删空目录 | /ni/ | nich 空 |
| `fi` | 文件详情 | /fi/ | file |
| `mo` | 改权限 | /mo/ | modus |
| `ci` | 改属主 | /ci/ | chief |
| `wa` | 查找 | /wa/ | wander |
| `le` | 定位命令 | /le/ | locate |
| `pe` | 文件差异 | /pe/ | peer 对照 |
| `op` | 文件比较 | /op/ | opposite |

## 文本系 (T)

| 命令 | 作用 | 读音 | 词源 |
|---|---|---|---|
| `ba` | 搜索文本 | /ba/ | bar 扫描 |
| `ko` | 前 N 行 | /ko/ | kopf 头 |
| `lu` | 后 N 行 | /lu/ | lustrum 尾 |
| `wc` | 计数 | /wc/ | word count |
| `hi` | 排序 | /hi/ | hierarchical |
| `nu` | 去重 | /nu/ | numero one |
| `mi` | 切列 | /mi/ | mince |
| `ze` | 替换字符 | /ze/ | zetesis |
| `pf` | 格式化输出 | /pf/ | printf |
| `pi` | 分流 | /pi/ | pipe |
| `xo` | 参数展开 | /kso/ | xenos 外 |

## 系统系 (S)

| 命令 | 作用 | 读音 | 词源 |
|---|---|---|---|
| `eo` | 输出参数 | /eo/ | echo |
| `ti` | 时间 | /ti/ | time |
| `hu` | 当前身份 | /hu/ | human |
| `az` | 主机名 | /az/ | azimuth |
| `un` | 系统信息 | /un/ | universal |
| `en` | 环境变量 | /en/ | enviro |
| `zz` | 睡眠 | /zz/ | zizz 打盹 |
| `ak` | 空间占用 | /ak/ | acre |
| `ok` | 剩余空间 | /ok/ | occupancy |
| `na` | 路径末段 | /na/ | name |
| `di` | 路径父目录 | /di/ | dir |
| `ab` | 绝对路径 | /ab/ | absolute |
| `nul` | 空操作 | /nul/ | null |

## 星座系 (K，Draco 独有)

| 命令 | 作用 |
|---|---|
| `ky` | 星座总览 |
| `km` | 使用热力条 |
| `kf` | 事件时序流 |
| `kt` | 单工具轨迹 |
| `kj` | 星历 JSON |
| `kh` | 全量命令历史 |

> 包管理器仍叫 `dra`（Ruler / ru / ruto），不参与这套命名。

## 与 UNIX 的差异（不是换皮）

1. **长度**：全表统一 2 字母（1 个 3 字母），UNIX 里 2 字母命令仅 5 个。
2. **词库**：以「物质/刻度/方位/时间」为根，不取缩写，读得出音。
3. **星历**：每次调用都登记 `◇ <动词> <对象>`。
4. **错误码**：64–72 独立码段，不复用 errno。
5. **默认预演**：写操作非 Ruler 身份仅打印计划，返回 67。
6. **双轨输出**：`--json` 机器可读 / 缺省人类可读。
