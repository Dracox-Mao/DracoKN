# Draco Star

**`dra` — DracoKN 发行版的包管理器 + 一套原创的 2 字母命令集**

| 概念 | 命令 | 说明 |
|---|---|---|
| 包管理器 | `dra` | 拉取、查询、安装、卸载 |
| 超级用户 | **Ruler** | 拥有全部管理权限的身份 |
| 切换用户 | `ru` | `ru` 切到 Ruler，`ru <user>` 切到指定用户 |
| 单次提权 | `ruto` | 只对下一条命令授予 Ruler 权限 |

## 原生命令（48 个，全 2 字母）

不是给 `ls`/`grep` 加前缀，是**重新取名**：子音+母音结构，读得出音节，一命令一义。

完整命名表：[docs/NAMES.md](docs/NAMES.md)

### 文件系

| `hy` | `xi` | `to` | `cy` | `so` | `do` | `yo` | `ni` |
|---|---|---|---|---|---|---|---|
| 列目录 | 看文件 | 建文件 | 复制 | 移动 | 删除 | 建目录 | 删空目录 |

| `fi` | `mo` | `ci` | `wa` | `le` | `pe` | `op` |
|---|---|---|---|---|---|---|
| 文件详情 | 改权限 | 改属主 | 查找 | 定位命令 | 差异 | 比较 |

### 文本系

| `ba` | `ko` | `lu` | `wc` | `hi` | `nu` | `mi` | `ze` | `pf` | `pi` | `xo` |
|---|---|---|---|---|---|---|---|---|---|---|
| 搜索 | 前N行 | 后N行 | 计数 | 排序 | 去重 | 切列 | 替换 | 格式化 | 分流 | 参数展开 |

### 系统系

| `eo` | `ti` | `hu` | `az` | `un` | `en` | `zz` | `ak` | `ok` | `na` | `di` | `ab` | `nul` |
|---|---|---|---|---|---|---|---|---|---|---|---|---|
| 输出 | 时间 | 身份 | 主机 | 系统 | 环境 | 睡眠 | 占用 | 余量 | 末段 | 父目录 | 绝对路径 | 空操作 |

### 星座系（Draco 独有）

| `ky` | `km` | `kf` | `kt` | `kj` | `kh` |
|---|---|---|---|---|---|
| 总览 | 热力 | 时序流 | 单工具 | JSON | 全量历史 |

## 实测

```
$ eo --json "你好 Draco"
{"text":"你好 Draco","len":8}

$ to notes && eo "Draco Star 星历" >> notes
$ xi -n notes
     1	Draco Star 星历

$ wc notes
1        2        20       notes

$ ba 星历 notes
notes:1:Draco Star 星历

$ ky
═══════════ Draco Star 星座 ═══════════
  星点总数: 9

  eo     ▮▮ 2
  ba     ▮▮ 2
  yo     ▮ 1
  xi     ▮ 1
  to     ▮ 1
  hy     ▮ 1
  cy     ▮ 1

───── 最近事件 ─────
  12:17:57  eo     say        你好 Draco
  12:17:57  to     touch      notes
  12:17:57  eo     say        Draco Star 星历
  12:17:57  xi     read       notes
```

## 与 UNIX 的差异（不是换皮）

1. **长度统一**：全表 2 字母（唯一例外 `nul`）。UNIX 里 2 字母命令不到 5 个。
2. **取名词库**：物质/刻度/方位/时间四条词根，不是缩写堆。
3. **星历登记**：每次调用都往 `var/log/constellation.log` 写
   `<epoch>\t<tool>\t<verb>\t<object>\t<rc>`；`ky` 画成星系。
4. **错误码空间**：64–72 独立码段（64 用法 / 66 无输入 / 67 缺 Ruler /
   68 冲突 / 71 系统错 …），不复用 errno。
5. **默认预演**：写操作非 Ruler 身份只打印计划并返回 67，
   必须 `--apply` 或 `ru` 才真执行。
6. **双轨输出**：`--json` 机器可读；缺省人类可读。

## 立刻上手（先看这个，下面的才是包管理器）

```sh
export PATH=$PWD/bin:$PATH

eo hello                    # 输出
hy                          # 列目录
xi -n README.md             # 带行号看文件
ba Draco README.md          # 搜索
ky                          # 看星座
```

## 包管理器

| 类别 | 命令 |
|---|---|
| 查询 | `search` `info` `list [--all/--upgradable/--installed]` `files` `owner` `depends` `whatdepends` `which` `deps-tree` |
| 安装 | `install` `install-local` `reinstall` `upgrade [--dry-run]` |
| 卸载 | `remove [--force]` `autoremove` |
| 仓库 | `pull` `update` `sync` `clean` |
| 校验 | `check` `fix` `verify`（sha256） |
| 账本 | `history` `why` `policy` |
| 杂项 | `count` `version` `help` |

```
$ dra pull
$ dra install hello-editor
  dra: 权限不足 — “install hello-editor” 需要 Ruler 权限
$ ruto dra install hello-editor
  ruto: 本次授予 Ruler 权限 -> dra install hello-editor
  dra install: hello-editor 1.2.0 — DracoKN 文本编辑器
  ruto: 单次 Ruler 权限已回收
```

## 权限模型

```
user ──(ruto)──> 一次命令的 Ruler 权限 ──> exec dra ... ──> 票据销毁
  │
  └──(ru)─────> 会话身份变为 Ruler  ──> 后续命令直接放行
```

## 目录

```
bin/   48 个命令（dra/ru/ruto + 45 个 2 字母命令）
lib/   common.sh   包管理公共库（路径/日志/拓扑/反向依赖）
       selene.sh   工具公共库（星历/错误码/预演守卫）
etc/   dra.conf
repo/  示例仓库 index.list + 4 个包（含 .pkg.tar / sha256）
tests/ e2e.sh（包管理 27 项）pcore.sh（原生命令 57 项）
docs/  NAMES.md（命名表）DIFFERENCES.md（设计约定）
root/  包安装前缀
```

## 测试

```sh
sh tests/pcore.sh    # 原生命令 57 项
sh tests/e2e.sh      # 包管理器 27 项
```
