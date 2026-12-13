## 🎯 长期目标 · Draco Star 远程包仓库（2026-12-13 立项，**暂不开工**）

> 定位：Draco Star 从「工程内 `repo/` 本地目录」升级成「组织级远程仓库」。
> 主人已定：**仓库归属组织 `dracox-camelot`** → https://github.com/dracox-camelot
>
> 状态：**只立项、只定方向，未写一行业务代码**。等主人点名再做。

### 一句话目标

用户只要把 **`<pkg>.tar.dra.co`**（二进制包）**或**一个 **源码自编译脚本** 丢进组织仓库，
其他人执行 `dra pull <pkg>` / `dra install <pkg>` 就能拿到。

---

### 一、现状障碍（已核实到具体行号，不是猜的）

| # | 障碍 | 证据位置 |
|---|---|---|
| 1 | **`cmd_pull` 只会 `cp` 本地文件**，`REPO` 当目录用；`lib/common.sh` 留了 `https://repo.draco-star.org/stable` 缺省值却没有 curl/wget 分支 | `dracostar/bin/dra:337-355`、`lib/common.sh:22` |
| 2 | **`.pkg.tar` 后缀硬编码 4 处**，改用 `.tar.dra.co` 必须同步改 | `bin/dra:24`（`ds_template`）、`bin/dra:426`（`cmd_verify`）、`bin/dra:261`（`cmd_install_local`）、`cmd_pull` 里的 `*.pkg.tar` 通配 |
| 3 | **完全没有 build 阶段**：`ds_template` 只解包 + 补占位 shell，源码包无从下手 | `bin/dra:20-52` |
| 4 | **`files=` 缺失时自动造 shell 桩** —— 远程仓库一旦接入，用户会以为装上了，其实是假命令 | `ds_template` 里 `[ -f "$root/$f" ] || printf '#!/bin/sh ... > "$root/$f"` |
| 5 | **`arch=` 写死 `i386`**，无架构过滤能力 | `repo/*/pkg.info` |
| 6 | **无签名/信任链**：`cmd_verify` 只是「有 sha256 就比一下」，默认放行 | `bin/dra:420-433` |
| 7 | **索引靠人肉维护**：`index.list` 纯文本三列，多人上传必然打架 | `repo/index.list` |

### 二、已拍板的方向

1. **仓库 = 组织 `dracox-camelot`**，主分支放索引与元数据，包体走「分支 or Releases 二选一」（倾向 Releases，2 GB 上限 + 上传走 API 不与索引冲突）。
2. **包格式定名 `<pkg>.tar.dra.co`**（tar 按内容识别，扩展名只是约定），一次性改掉 4 处硬编码。
3. **源码包可自编译**：`pkg.info` 增加 `source=` / `build=` / `builddeps=`。
4. **索引自动化**：GitHub Actions 扫描包目录重建 `index.list`；本地侧 `dra publish` 复用 `scripts/api_push.py` 那套 Git Data API（PRoot 下 git 全挂时的唯一可行路）。

### 三、目录与元数据设计（草案，未落地）

```
dracox-camelot/                  ← 组织
└── repo/  (分支 main)
    ├── index.list               ← 自动生成
    ├── <pkg>/
    │   ├── pkg.info
    │   ├── <pkg>.tar.dra.co     ← 二进制包（或放 Releases）
    │   └── build.sh             ← 源码包自编译
    └── trusted.list             ← 允许进 rootfs 的签名者/包（可选）
```

`pkg.info` 草案：

```ini
name=fastfetch
version=1.0.0
arch=i386                      # i386 | x86_64 | any
description=系统信息展示
files=bin/fastfetch
sha256=…
source=https://…/fastfetch-1.0.0.tar.gz     # 有 source 无包体时走自编译
build=./configure --prefix=@ROOT@ && make && make install
builddeps=make,gcc
depends=
```

### 四、`dra` 需要新增/改造的能力

| 子命令 | 改动 |
|---|---|
| `dra pull [pkg...]` | 远端模式：按 `REPO` 前缀分流 `http(s)` → `curl -fL`；先拉 `index.list` 比对版本，只拉缺的包体 |
| `dra install` | 解包前严格校验 `files=` 清单，**不再造 shell 桩**；远程包 sha256 缺失直接拒绝 |
| `dra build <pkg>` | **新增**：有 `source` 无包体时，`curl` 源码 → 解到 `var/tmp/` → 跑 `build`（`@ROOT@` 展开为安装根）→ 产出 `CACHE/<pkg>/<pkg>.tar.dra.co` |
| `dra publish <dir>` | **新增**：读 `pkg.info` → `tar` 打包 → GitHub API 上传 → 触发索引重建 |
| `dra verify` | 改为**默认开启**，sha256 缺失即失败；预留签名位 |

### 五、必须回答的开放问题（做之前要定）

1. **信任模型**：谁能往组织里推包？全部包都进 rootfs 等于把 Ruler 权限外包。方案候选 ——（a）`trusted.list` 白名单；（b）Release 流程签名 + 公钥内置；（c）只允许组织成员推送 + `dra publish` 走 PR 审核。
2. **索引与包体谁先谁后**：Releases 上传成功才更新 `index.list`，避免索引指向不存在的包。
3. **缓存失效**：同版本重传（覆盖）时的处理策略（现在 `--clobber` 会静默换文件）。
4. **离线可复现**：`dra pull --lock` 生成锁文件，把 sha256 钉死，方便 CI 复现。
5. **`.tar.dra.co` 与 `.pkg.tar` 的兼容期**：是否双读一段时间，还是直接切换（建议直接切换，用户基数还小）。

### 六、执行顺序建议（分四步，每步可独立验收）

| 步 | 内容 | 验收 |
|---|---|---|
| **S1** | 后缀统一 `.tar.dra.co` + `dra pull` 远端模式（只拉索引和包体，不改打包格式） | 指向 `dracox-camelot/repo` 能 pull 到官方 demo 包 |
| **S2** | 索引自动化（Actions 重建 `index.list`）+ `dra publish` | 丢一个包进仓库，用户 `dra pull` 能拿到新版本 |
| **S3** | 源码自编译（`source`/`build` + `dra build`） | 只提交脚本即可安装 |
| **S4** | 信任链（sha256 强制 + 可选签名）+ `--lock` | `dra verify` 默认开、篡改包被拒 |

> **S1 不做完，S2/S3 都是在沙地上盖楼。**

---

