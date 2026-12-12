# Draco Star 用户态工具链 — 设计约定

## ★ 与 UNIX 的差异（这是我们自己的东西）

### 1. 每个命令都带「星历」输出
draco-* 工具在 stderr 打一行 `◇ <verb> <object>`，记录「谁对什么做了什么」，
可被 `star` 汇总成星系。

```
$ draco-ls /tmp
◇ list /tmp
a.txt  b.txt  c/
```

### 2. 统一的错误码空间（不是 errno 的复制）

| 码 | 名称 | 含义 |
|---|---|---|
| 0 | OK | 成功 |
| 64 | USAGE | 用法错误 |
| 65 | DATAFMT | 数据格式错误 |
| 66 | NOINPUT | 输入不存在 |
| 67 | NOPERM | 需要 Ruler |
| 68 | CONFLICT | 资源冲突 |
| 69 | UNAVAIL | 服务不可用 |
| 70 | SOFTWARE | 内部错误 |
| 71 | OSERR | 操作系统错误 |
| 72 | CRITICAL | 临界失败 |

### 3. 一切可被 `star` 观测
每个工具写结构化星历到 `var/log/constellation.log`：

```
<epoch>\t<tool>\t<verb>\t<object>\t<rc>
```

### 4. 输出双轨
`--json` 机器可读（行分隔 JSON）；缺省人类可读。

### 5. 破坏性操作默认「预演」
非 Ruler 身份下只打印将要发生什么并以 67 退出，除非显式 `--apply`。
