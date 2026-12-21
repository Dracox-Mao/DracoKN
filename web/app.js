/* ============================================================
   AAROS 终端模拟器 — Draco Star 前端复刻
   纯前端，无后端依赖
   ============================================================ */
(() => {
"use strict";

const $ = s => document.querySelector(s);
const out   = $("#out");
const term  = $("#term");
const input = $("#input");
const ps1   = $("#ps1");
const badge = $("#badge");
const foot  = $("#foot-state");
const lights = $("#lights");

/* 状态氛围灯: idle=就绪(绿) / busy=执行中(黄) / err=报错(红) */
function setLights(state) {
  if (lights) lights.setAttribute("data-state", state);
}

const PASS_RAW = "dracoxmao";
const ROYAL_HASH16 = "6f1e2b0e9a3d4c57";

const REPO = {
  "hello-editor":  { version: "1.2.0", arch: "i386", desc: "DracoKN 文本编辑器", files: ["bin/hello-editor"] },
  "fastfetch":     { version: "0.9.3", arch: "i386", desc: "系统信息炫彩展示（无连线天龙座星点 Logo）", files: ["bin/fastfetch"] },
  "dracokn-tools": { version: "0.1.0", arch: "i386", desc: "DracoKN 内核调试工具集", depends: ["fastfetch"], files: ["bin/dracokn-tools"] },
  "star-shell":    { version: "2.0.0", arch: "i386", desc: "Draco Star 默认命令解释器", files: ["bin/star-shell"] }
};

const LOGO = [
  "                          #   #",
  "                         #     #",
  "                           #",
  "             #   #         #",
  "           #       #",
  "                     #     #",
  "         #             #",
  "                       #   #",
  "       #                 # #"
].join("\n");

const S = {
  ident: "user",
  cwd: "/",
  dirs: { "/": ["boot", "EFI", "repo", "var", "README.md", "dracokn.bin"] },
  files: {
    "/README.md": ["# AAROS", "Ada x Assembly x Rust OS", "Kernel: DracoKN v0.1", "包管理: Draco Star (dra / ru / ruto)"]
  },
  installed: {},
  constellation: [],
  history: [],
  histIdx: -1,
  booted: false,
  theme: 0   // 0=深海极光 ocean / 1=樱粉 sakura / 2=纯白 white
};

const THEMES = [
  { id: "ocean",  name: "深海极光" },
  { id: "sakura", name: "樱 粉" },
  { id: "white",  name: "纯 白" }
];
function applyTheme() {
  const t = THEMES[S.theme];
  document.body.setAttribute("data-theme", t.id);
  const pill = $("#pill-theme");
  if (pill) pill.textContent = "◐ " + t.name;
}
function cycleTheme() { S.theme = (S.theme + 1) % 3; applyTheme(); }
document.addEventListener("DOMContentLoaded", () => {
  const tp = $("#pill-theme");
  if (tp) tp.addEventListener("click", cycleTheme);
});

const isRuler = () => S.ident === "Ruler" || S.ident === "Royal";
const now = () => Date.now();

function esc(s) {
  return String(s).replace(/[&<>]/g, c => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;" }[c]));
}
function write(html) { out.insertAdjacentHTML("beforeend", html + "\n"); scrollDown(); }
function line(text, cls) { write(cls ? '<span class="' + cls + '">' + esc(text) + "</span>" : esc(text)); }
function raw(html) { write(html); }
function scrollDown() { term.scrollTop = term.scrollHeight; }

function emit(tool, verb, obj) {
  S.constellation.push({ t: now(), tool, verb, obj: obj || "" });
  if (S.constellation.length > 300) S.constellation.shift();
}

function promptHtml() {
  const name = S.ident === "Royal" ? "Royal" : S.ident === "Ruler" ? "ruler" : "user";
  const sym  = S.ident === "Royal" ? "≠" : S.ident === "Ruler" ? "＊" : "&";
  const path = S.cwd === "/" ? "/./" : S.cwd + "/";
  return '<span class="at">' + name + "@AAROS：</span>" +
         '<span class="path">' + esc(path) + "</span>" +
         '<span class="sym">' + sym + "</span> ";
}
function echo(cmd) {
  write('<span class="prompt-echo">' + promptHtml() + "</span><span>" + esc(cmd) + "</span>");
}
function renderPrompt() {
  ps1.innerHTML = promptHtml();
  const royal = S.ident === "Royal";
  const ruler = S.ident === "Ruler";
  badge.textContent = royal ? "Royal · 帝皇权限" : ruler ? "Ruler · 超级用户" : "Ada × Assembly × Rust";
  badge.style.borderColor = royal ? "rgba(255,111,156,.55)" : ruler ? "rgba(57,211,160,.55)" : "";
  badge.style.color = royal ? "#ff9dbb" : ruler ? "#6ff0c0" : "";
  foot.textContent = S.ident + " · " + S.cwd;
  // 桌面顶栏 / 标签页
  const pill = $("#pill-ident");
  if (pill) {
    pill.textContent = royal ? "Royal" : ruler ? "Ruler" : "user";
    pill.style.color = royal ? "#ff9dbb" : ruler ? "#6ff0c0" : "";
    pill.style.borderColor = royal ? "rgba(255,111,156,.55)" : ruler ? "rgba(57,211,160,.55)" : "";
  }
  const tabTitle = document.querySelector(".tab-title");
  if (tabTitle) tabTitle.textContent = "draco-star — " + (royal ? "Royal" : ruler ? "ruler" : "user") + "@AAROS: " + (S.cwd === "/" ? "/" : S.cwd);
}

function fnvHex(str) {
  let h1 = 0x811c9dc5, h2 = 0x01000193;
  for (let i = 0; i < str.length; i++) {
    const c = str.charCodeAt(i);
    h1 = Math.imul(h1 ^ c, 0x01000193) >>> 0;
    h2 = Math.imul(h2 + c * 31, 0x85ebca6b) >>> 0;
  }
  return (h1.toString(16).padStart(8, "0") + h2.toString(16).padStart(8, "0")).slice(0, 16);
}

function absPath(p) {
  if (!p) return S.cwd;
  const base = p.charAt(0) === "/" ? p : (S.cwd === "/" ? "/" + p : S.cwd + "/" + p);
  const parts = [];
  base.split("/").forEach(seg => {
    if (!seg || seg === ".") return;
    if (seg === "..") { parts.pop(); return; }
    parts.push(seg);
  });
  return "/" + parts.join("/");
}
function parentOf(p) { const i = p.lastIndexOf("/"); return i <= 0 ? "/" : p.slice(0, i); }
function baseOf(p) { const i = p.lastIndexOf("/"); return i < 0 ? p : p.slice(i + 1); }
function listDir(p) { return S.dirs[p === "/" ? "/" : p] || []; }

/* ================= 命令表 ================= */
const CMD = {};

/* ---- 包管理器 ---- */
CMD.dra = args => {
  const sub = args[0] || "help";
  const rest = args.slice(1);
  emit("dra", sub, rest.join(" "));
  switch (sub) {
    case "help":
      raw('<span class="c-info">Draco Star (dra) — 包管理器 v2</span>（AAROS 终端模拟）\n' +
        '  <span class="c-b">查询</span>  dra search &lt;kw&gt; | dra info &lt;pkg&gt; | dra list [--all|--installed]\n' +
        '        dra files &lt;pkg&gt; | dra depends &lt;pkg&gt; | dra whatdepends &lt;pkg&gt;\n' +
        '  <span class="c-b">安装</span>  dra install &lt;pkg...&gt;   需要 Ruler 权限\n' +
        '  <span class="c-b">卸载</span>  dra remove &lt;pkg...&gt;\n' +
        '  <span class="c-b">仓库</span>  dra pull | dra update | dra clean\n' +
        '  <span class="c-b">杂项</span>  dra count | dra version');
      return 0;

    case "version": line("dra 2.0.0 (Draco Star / AAROS)", "c-ok"); return 0;
    case "pull":  line("dra pull: 已拉取索引, " + Object.keys(REPO).length + " 个包可用", "c-ok"); return 0;
    case "update":line("dra update: 索引已刷新", "c-ok"); return 0;
    case "clean": line("dra clean: 缓存已清空", "c-ok"); return 0;

    case "search": {
      const kw = (rest[0] || "").toLowerCase();
      const hits = Object.keys(REPO).filter(n => n.indexOf(kw) >= 0 || REPO[n].desc.toLowerCase().indexOf(kw) >= 0);
      if (!hits.length) { line("dra search: 未找到 “" + kw + "”", "c-warn"); return 1; }
      hits.forEach(n => raw('  <span class="c-info">' + n + '</span> <span class="c-dim">' + REPO[n].version + "</span>  " + esc(REPO[n].desc)));
      return 0;
    }

    case "info": {
      const p = rest[0], m = REPO[p];
      if (!m) { line("dra info: 仓库没有 " + p, "c-err"); return 1; }
      raw('<span class="c-info">' + p + "</span> " + m.version + " (" + m.arch + ")\n  " + esc(m.desc) +
        "\n  files: " + m.files.join(", ") +
        (m.depends ? "\n  depends: " + m.depends.join(", ") : "") +
        "\n  状态: " + (S.installed[p] ? "已安装 " + S.installed[p] : "未安装"));
      return 0;
    }

    case "list": {
      const all = rest[0] === "--all";
      const keys = all ? Object.keys(REPO) : Object.keys(S.installed);
      if (!keys.length) { line("dra list: 尚未安装任何包", "c-dim"); return 0; }
      raw('<span class="c-dim">PACKAGE             VERSION</span>');
      keys.forEach(k => {
        const v = S.installed[k] || (REPO[k] && REPO[k].version) || "?";
        raw('<span class="c-info">' + k.padEnd(19) + "</span>" + v);
      });
      return 0;
    }

    case "files": {
      const m = REPO[rest[0]];
      if (!m) { line("dra files: 未知包", "c-err"); return 1; }
      m.files.forEach(f => line("/" + f, "c-info"));
      return 0;
    }
    case "depends": {
      const m = REPO[rest[0]];
      line(m && m.depends ? m.depends.join(" ") : "(无依赖)", "c-dim");
      return 0;
    }
    case "whatdepends": {
      const hits = Object.keys(REPO).filter(n => (REPO[n].depends || []).indexOf(rest[0]) >= 0);
      line(hits.length ? hits.join(" ") : "(无反向依赖)", "c-dim");
      return 0;
    }
    case "count":
      line("仓库 " + Object.keys(REPO).length + " 个包, 已装 " + Object.keys(S.installed).length, "c-info");
      return 0;

    case "install": {
      if (!rest.length) { line("用法: dra install <pkg...>", "c-warn"); return 64; }
      if (!isRuler()) {
        raw('<span class="c-err">dra: 权限不足 — “install ' + esc(rest.join(" ")) + '” 需要 Ruler 权限</span>\n' +
          '     提权方式: <span class="c-info">ruto dra install ' + esc(rest.join(" ")) + "</span>\n" +
          '     或先切身份: <span class="c-info">ru</span> / <span class="c-royal">ru --R</span>');
        return 77;
      }
      rest.forEach(p => doInstall(p));
      return 0;
    }

    case "remove": {
      if (!isRuler()) { line("dra: 权限不足 — 需要 Ruler 权限", "c-err"); return 77; }
      const p = rest.filter(a => a.charAt(0) !== "-")[0];
      if (!S.installed[p]) { line("dra remove: " + p + " 未安装", "c-warn"); return 1; }
      delete S.installed[p];
      line("dra remove: " + p + " 已卸载", "c-ok");
      return 0;
    }

    default:
      line("dra: 未知子命令 “" + sub + "”，试试 dra help", "c-warn");
      return 64;
  }
};

function doInstall(p) {
  const m = REPO[p];
  if (!m) { line("dra install: 未找到 " + p + " 的元数据 (先 dra pull)", "c-err"); return 1; }
  if (S.installed[p]) { line("dra install: " + p + " 已安装 (" + S.installed[p] + "), 跳过", "c-dim"); return 0; }
  (m.depends || []).forEach(d => { if (!S.installed[d]) { line("dra install: " + p + " 依赖 " + d + ", 先安装", "c-dim"); doInstall(d); } });
  S.installed[p] = m.version;
  line("dra install: " + p + " " + m.version + " — " + m.desc, "c-ok");
  emit("dra", "install", p);
  return 0;
}

/* ---- 身份 ---- */
CMD.ru = async args => {
  if (args.indexOf("-h") >= 0 || args.indexOf("--help") >= 0) {
    line("用法: ru [-l] [user]    (默认切到 Ruler)");
    line("      ru -w            查看当前身份");
    line("      (隐藏入口未列出)", "c-dim");
    return 0;
  }
  if (args.indexOf("-w") >= 0 || args.indexOf("--whoami") >= 0) {
    line("当前身份: " + S.ident, "c-info");
    return 0;
  }
  if (args.indexOf("--R") >= 0) {
    const pass = await readSecret();
    if (pass === null) { line("ru: 已取消", "c-dim"); return 77; }
    if (pass !== PASS_RAW) { line("ru: 帝皇密码错误, 身份未变更", "c-err"); return 77; }
    S.ident = "Royal";
    renderPrompt();
    raw('<span class="c-royal">ru: 已切换到 Royal</span>\n\n' +
      '  当前身份       : <span class="c-royal">Royal</span>\n' +
      '  会话票据       : /run/dra.identity\n' +
      '  单次 Ruler 权限 : ruto dra &lt;command&gt;\n');
    return 0;
  }
  const users = args.filter(a => a.charAt(0) !== "-");
  const target = users.length ? users[users.length - 1] : "Ruler";
  S.ident = target;
  renderPrompt();
  line("ru: 已切换到 " + target, "c-ok");
  line("");
  line("  当前身份       : " + target);
  line("  会话票据       : /run/dra.identity");
  line("  单次 Ruler 权限 : ruto dra <command>");
  return 0;
};

CMD.ruto = args => {
  const cmd = args.join(" ");
  if (!cmd) { line("用法: ruto <command>", "c-warn"); return 64; }
  line("ruto: 本次授予 Ruler 权限 -> " + cmd, "c-info");
  const backup = S.ident;
  S.ident = "Ruler";
  renderPrompt();
  const rc = run(cmd);
  S.ident = backup;
  renderPrompt();
  line("ruto: 单次 Ruler 权限已回收", "c-dim");
  return rc;
};

/* ---- 文件系 ---- */
CMD.hy = args => {
  emit("hy", "list", S.cwd);
  const target = args.filter(a => a.charAt(0) !== "-")[0];
  const p = absPath(target || S.cwd);
  const items = listDir(p);
  if (!items.length) { line("hy: " + p + " 不存在或为空", "c-warn"); return 1; }
  const long = args.indexOf("-l") >= 0;
  items.forEach(it => {
    const child = p === "/" ? "/" + it : p + "/" + it;
    const isDir = !!S.dirs[child];
    if (long) {
      raw((isDir ? "d" : "-") + "rw-r--r--  root root  " +
        (isDir ? "      0" : "   4096") + "  " +
        (isDir ? '<span class="c-info">' + esc(it) + "/</span>" : esc(it)));
    } else {
      raw(isDir ? '<span class="c-info">' + esc(it) + "/</span>" : esc(it));
    }
  });
  return 0;
};

CMD.xi = args => {
  const f = args.filter(a => a.charAt(0) !== "-")[0];
  if (!f) { line("用法: xi [-n] file", "c-warn"); return 64; }
  const c = S.files[absPath(f)];
  if (!c) { line("xi: 无法读取 " + f, "c-err"); return 1; }
  emit("xi", "read", f);
  c.forEach((l, i) => raw(args.indexOf("-n") >= 0
    ? '<span class="c-dim">' + String(i + 1).padStart(6) + "\t</span>" + esc(l)
    : esc(l)));
  return 0;
};

CMD.to = args => {
  const f = args.filter(a => a.charAt(0) !== "-")[0];
  if (!f) { line("用法: to [--apply] file", "c-warn"); return 64; }
  emit("to", "touch", f);
  if (!isRuler() && args.indexOf("--apply") < 0) {
    raw('<span class="c-warn">◇ 预演 · 触碰 ' + esc(f) + "</span>\n  身份 " + S.ident +
      " 缺少 Ruler 权限\n  提权: <span class=\"c-info\">ruto to " + esc(f) + "</span>\n  或尾部加 --apply 强制");
    return 67;
  }
  const p = absPath(f);
  S.files[p] = S.files[p] || [];
  const par = parentOf(p), nm = baseOf(p);
  if (S.dirs[par] && S.dirs[par].indexOf(nm) < 0) S.dirs[par].push(nm);
  line("to: 已建立 " + p, "c-ok");
  return 0;
};

CMD.yo = args => {
  const d = args.filter(a => a.charAt(0) !== "-")[0];
  if (!d) { line("用法: yo [--apply] dir", "c-warn"); return 64; }
  emit("yo", "mkdir", d);
  if (!isRuler() && args.indexOf("--apply") < 0) { line("◇ 预演 · 建目录（需要 Ruler 或 --apply）", "c-warn"); return 67; }
  const p = absPath(d);
  S.dirs[p] = S.dirs[p] || [];
  const par = parentOf(p), nm = baseOf(p);
  if (S.dirs[par] && S.dirs[par].indexOf(nm) < 0) S.dirs[par].push(nm);
  line("yo: 已建立目录 " + p, "c-ok");
  return 0;
};

CMD.do = args => {
  const f = args.filter(a => a.charAt(0) !== "-")[0];
  if (!f) { line("用法: do [--apply] path", "c-warn"); return 64; }
  emit("do", "remove", f);
  if (!isRuler() && args.indexOf("--apply") < 0) { line("◇ 预演 · 删除（需要 Ruler 或 --apply）", "c-warn"); return 67; }
  const p = absPath(f);
  delete S.files[p];
  delete S.dirs[p];
  const par = parentOf(p), nm = baseOf(p);
  if (S.dirs[par]) S.dirs[par] = S.dirs[par].filter(x => x !== nm);
  line("do: 已删除 " + p, "c-ok");
  return 0;
};

/* ---- 文本系 ---- */
CMD.eo = args => {
  const json = args.indexOf("--json") >= 0;
  const noNL = args.indexOf("-n") >= 0;
  const text = args.filter(a => a.charAt(0) !== "-").join(" ");
  emit("eo", "say", text);
  if (json) raw('{"text":"' + text.replace(/"/g, '\\"') + '","len":' + text.length + "}");
  else if (noNL) raw(esc(text));
  else line(text);
  return 0;
};

CMD.ba = args => {
  const clean = args.filter(a => a.charAt(0) !== "-");
  const pat = clean[0];
  if (!pat) { line("用法: ba pattern [file...]", "c-warn"); return 64; }
  emit("ba", "search", pat);
  const files = clean.slice(1);
  const keys = files.length ? files.map(absPath) : Object.keys(S.files);
  let hit = 0;
  keys.forEach(k => (S.files[k] || []).forEach((l, i) => {
    if (l.indexOf(pat) >= 0) {
      hit++;
      raw('<span class="c-dim">' + esc(baseOf(k)) + ":" + (i + 1) + ":</span>" + esc(l));
    }
  }));
  if (!hit) line("(无匹配)", "c-dim");
  return hit ? 0 : 1;
};

CMD.wc = args => {
  const f = args.filter(a => a.charAt(0) !== "-")[0];
  if (!f) { line("用法: wc file", "c-warn"); return 64; }
  const c = S.files[absPath(f)];
  if (!c) { line("wc: 无法读取", "c-err"); return 1; }
  emit("wc", "count", f);
  const txt = c.join("\n");
  raw(c.length + "        " + txt.split(/\s+/).filter(Boolean).length + "        " + txt.length + "       " + esc(f));
  return 0;
};

/* ---- 系统系 ---- */
CMD.ti = args => {
  emit("ti", "time", "");
  const d = new Date();
  if (args.indexOf("--epoch") >= 0 || args.indexOf("+%s") >= 0) line(String(Math.floor(d.getTime() / 1000)));
  else if (args.indexOf("--json") >= 0) raw('{"epoch":' + Math.floor(d.getTime() / 1000) + ',"iso":"' + d.toISOString() + '","tz":"CST"}');
  else line(d.toString());
  return 0;
};

CMD.hu = args => {
  emit("hu", "whoami", S.ident);
  if (args.indexOf("--json") >= 0) raw('{"identity":"' + S.ident + '","ruler":' + isRuler() + ',"uid":' + (S.ident === "user" ? 1000 : 0) + "}");
  else line(S.ident, S.ident === "Royal" ? "c-royal" : "c-info");
  return 0;
};

CMD.az = () => {
  emit("az", "host", "");
  const d = new Date();
  raw("AAROS@draco (i386)\n  本地时间: " + d.toLocaleString("zh-CN") + "\n  宿主: " + (navigator.platform || "browser"));
  return 0;
};

CMD.un = args => {
  emit("un", "uname", args.join(" "));
  if (args.indexOf("-a") >= 0) line("AAROS DracoKN 0.1 i386 Ada-x-Rust-x-ASM");
  else if (args.indexOf("-m") >= 0) line("i386");
  else if (args.indexOf("-s") >= 0) line("AAROS");
  else if (args.indexOf("-r") >= 0) line("0.1");
  else line("AAROS");
  return 0;
};

CMD.ab = args => { if (!args[0]) { line("用法: ab path", "c-warn"); return 64; } line(absPath(args[0])); return 0; };
CMD.di = args => { line(parentOf(absPath(args[0] || S.cwd))); return 0; };
CMD.na = args => { line(baseOf(absPath(args[0] || S.cwd))); return 0; };
CMD.zz = args => { line("zz: 已睡 " + (args[0] || "0") + " 秒", "c-dim"); return 0; };
CMD.nul = () => 0;

/* ---- 星座系 ---- */
CMD.ky = () => {
  emit("ky", "overview", "");
  if (!S.constellation.length) { line("星座还没有星点", "c-dim"); return 0; }
  raw('<span class="star">═══════════ Draco Star 星座 ═══════════</span>');
  raw('  星点总数: <span class="c-info">' + S.constellation.length + "</span>\n");
  const cnt = {};
  S.constellation.forEach(e => { cnt[e.tool] = (cnt[e.tool] || 0) + 1; });
  Object.keys(cnt).sort((a, b) => cnt[b] - cnt[a]).slice(0, 10).forEach(t => {
    raw("  " + '<span class="c-info">' + t.padEnd(6) + '</span> <span class="star">' +
      new Array(Math.min(cnt[t], 40) + 1).join("▮") + "</span> " + cnt[t]);
  });
  raw("\n───── 最近事件 ─────");
  S.constellation.slice(-10).forEach(e => {
    const t = new Date(e.t).toLocaleTimeString("zh-CN", { hour12: false });
    raw('  <span class="c-dim">' + t + '</span>  <span class="c-info">' + String(e.tool).padEnd(6) +
      "</span> " + String(e.verb).padEnd(10) + esc(e.obj));
  });
  return 0;
};

/* ---- 内置程序 ---- */
CMD.fastfetch = () => {
  if (!S.installed["fastfetch"]) {
    line("fastfetch: 未安装 — 找不到可执行文件", "c-err");
    line("  安装: ruto dra install fastfetch  (或先 ru)", "c-dim");
    return 127;
  }
  emit("fastfetch", "show", "");
  const who = S.ident === "Royal" ? "Royal" : S.ident === "Ruler" ? "ruler" : "user";
  const rows = [
    ["OS", "AAROS (Ada x Assembly x Rust OS)"],
    ["Kernel", "DracoKN v0.1 (i386 Multiboot ELF32)"],
    ["Boot", "El Torito BIOS / BOOTX64.EFI"],
    ["Langs", "Ada 2012 + Assembly + Rust (no_std)"],
    ["Shell", "Draco Star (dra / ru / ruto)"],
    ["Display", "VGA 80x25 + COM1 16550 UART"],
    ["Constell", "Draco (no lines)"]
  ];
  const logoLines = LOGO.split("\n");
  const n = Math.max(logoLines.length + 2, rows.length);
  let html = "";
  for (let i = 0; i < n; i++) {
    if (i === 0) {
      html += '<span class="logo-block">' + esc(logoLines[0]) + '</span>  <span class="c-info">' + who + "@AAROS</span>";
    } else if (i === 1) {
      html += '<span class="logo-block">' + esc(logoLines[1]) + '</span>  <span class="c-dim">-----------</span>';
    } else {
      const lg = logoLines[i] !== undefined ? '<span class="logo-block">' + esc(logoLines[i]) + "</span>" : "";
      const pad = " ".repeat(Math.max(2, 30 - (logoLines[i] || "").length));
      const r = rows[i - 2];
      html += lg + pad + (r ? '<span class="c-b c-warn">' + r[0] + "</span>: " + esc(r[1]) : "");
    }
    html += "\n";
  }
  raw(html.replace(/\n$/, ""));
  return 0;
};

CMD.dracokn = () => {
  emit("dracokn", "trace", "");
  raw('<span class="c-royal">DracoKN 内核 · 三语言接力启动链</span>\n\n' +
    "  boot.asm  (Multiboot 0x1BADB002, 16 KiB 栈)\n" +
    '    └─► <span class="c-info">Rust</span>  dracokn_init()        VGA + COM1 + 算术演示\n' +
    '         └─► <span class="c-warn">ASM</span>   draco_ada_boot()     VRF: %edi 指向 64 KiB vstack\n' +
    '              └─► <span class="c-ok">Ada</span>  DracoKN_Init\n' +
    '                    ├─► dracokn_rust_alive()  = 0xAA55AA55\n' +
    '                    ├─► draco_mul32(123,456) = 561\n' +
    '                    ├─► primes(&lt;50) = 15\n' +
    '                    └─► fib(12) = 144');
  return 0;
};

CMD.thanks = () => {
  emit("thanks", "credit", "");
  const R = '<span class="c-royal">';
  const E = "</span>";
  raw(R + "╔══════════════════════════════════════════════════════════════╗" + E);
  raw(R + "║            A A R O S   ·   T H A N K S   Y O U               ║" + E);
  raw(R + "╚══════════════════════════════════════════════════════════════╝" + E);
  raw("");
  raw('<span class="c-info">◆ 发行版</span>  AAROS  —— 为了纪念 <span class="c-b c-warn">A</span>da、<span class="c-b c-warn">A</span>ssembly、<span class="c-b c-warn">R</span>ust 三种语言');
  raw("          它们风格迥异，却在这颗小小的内核里并肩工作。");
  raw("");
  raw('<span class="c-info">◆ 内核</span>    DracoKN —— 32 位 i386 Multiboot，三语言接力');
  raw('          <span class="c-dim">Rust</span> 写控制台，<span class="c-dim">汇编</span> 搭跳板，<span class="c-dim">Ada</span> 跑强类型逻辑');
  raw("");
  raw('<span class="c-info">◆ 图形</span>    <span class="c-b">KIOSK.EFI</span> — UEFI GOP 点阵外壳 (5×7 自绘字形)');
  raw('          <span class="c-ok">cage</span> · <span class="c-ok">weston kiosk-shell</span> · <span class="c-ok">WebKit2GTK / WPE</span>');
  raw('          让 HTML 终端有机会跑到裸机屏幕上');
  raw("");
  raw('<span class="c-info">◆ 字体</span>    <span class="c-b">Ubuntu Sans Mono Bold</span> 1.100');
  raw("          © 2011, 2022, 2023 Canonical Ltd.");
  raw('          依据 <span class="c-ok">Ubuntu Font Licence 1.0</span> 开源发布');
  raw('          <span class="c-dim">https://ubuntu.com/legal/font-licence</span>');
  raw("          以及 <span class=\"c-b\">Noto Sans CJK</span>（SIL OFL 1.1）补足中文字形");
  raw("");
  raw('<span class="c-info">◆ 开源</span>    binutils · GCC · GNAT · rustc · clang/LLD · nasm');
  raw('          <span class="c-dim">xorriso · QEMU · weston · cage · WebKitGTK</span>');
  raw('          <span class="c-dim">dulwich · pygit2 —— 每一个「开源的就是好使」的角落</span>');
  raw("");
  raw('<span class="c-info">◆ 工具链</span>  GCC/GNAT · nasm · clang/lld · rustc · xorriso · QEMU');
  raw("<span class=\"c-info\">◆ 致谢</span>    Canonical（字体）· 上述所有开源项目");
  raw('          以及 <span class="c-b c-warn">Dracox-Mao</span> —— 提出 AAROS、折腾引导、');
  raw('          在无数个「再试一次」里把它往前推了一步。');
  raw("");
  raw('<span class="c-info">◆ 协议</span>    DracoKN / AAROS 本身以 <span class="c-ok">MITNC-1.0</span> 协议开源');
  raw("");
  raw('<span class="c-dim">──────────────────────────────────────────────────────────────</span>');
  raw('<span class="c-dim">  开源的好，好使就好。愿每一个啃内核的夜晚都有回声。</span>');
  raw('<span class="c-dim">  github.com/Dracox-Mao/DracoKN</span>');
  return 0;
};

CMD.he = () => {
  raw('<span class="c-info">AAROS · Draco Star 命令速查</span>\n\n' +
    '  <span class="c-b">身份</span>    ru · ru --R · ruto &lt;cmd&gt; · hu\n' +
    '  <span class="c-b">包管理</span>  dra search | info | list | install | remove | pull\n' +
    '  <span class="c-b">文件</span>    hy 列目录 · xi 看文件 · to 建文件 · yo 建目录 · do 删除\n' +
    '  <span class="c-b">文本</span>    eo 输出 · ba 搜索 · wc 计数 · pf 格式化\n' +
    '  <span class="c-b">系统</span>    ti 时间 · un 系统 · az 主机 · ab/di/na 路径 · zz 睡眠\n' +
    '  <span class="c-b">星座</span>    ky 总览（每条命令都会落一个星点）\n' +
    '  <span class="c-b">硬件</span>    hwinfo 列硬件信息 · theme [ocean|sakura|white] 换主题\n' +
    '  <span class="c-b">内置</span>    fastfetch · dracokn · thanks · ver · clear · logout\n\n' +
    '<span class="c-dim">写操作需要 Ruler：ruto &lt;cmd&gt; 单次提权，或 ru 切换身份。</span>');
  return 0;
};

CMD.hwinfo = () => {
  emit("hwinfo", "enum", "");
  const rows = [
    ["CPU    厂商", "GenuineIntel (QEMU virtual CPU)"],
    ["CPU    家族", "family 6 / model 85 / stepping 1"],
    ["CPU    核心", "1 logical processor"],
    ["内存   常规", "640 KB conventional"],
    ["内存   扩展", "130048 KB extended (~127 MB)"],
    ["内存   合计", "约 128 MB"],
    ["显卡   FB  ", "GOP 1280x800 @ 0x80000000 (RGB)"],
    ["磁盘   ATA ", "primary master present (QEMU HDD)"],
    ["网卡   NIC ", "vendor 0x8086 / e1000"],
    ["网卡   MAC ", "52:54:00:12:34:56"],
    ["键盘   KBD ", "PS/2 8042, CN/EN via Ctrl+Space"],
    ["时钟   RTC ", "CMOS (UTC)"]
  ];
  raw('<span class="c-info">╔══ AAROS 硬件信息 / Hardware Enumeration ═══════════════════╗</span>');
  rows.forEach(r => {
    raw('<span class="c-warn">' + esc(r[0]) + "</span> : <span class=\"c-info\">" + esc(r[1]) + "</span>");
  });
  raw('<span class="c-dim">╚══════════════════════════════════════════════════════════════╝</span>');
  raw('<span class="c-dim">提示：内核真实读取用 control 面板的 hwinfo / cpu 命令（需重建 ISO）。</span>');
  return 0;
};

CMD.theme = args => {
  const a = (args[0] || "").toLowerCase();
  if (a === "ocean" || a === "deep") S.theme = 0;
  else if (a === "sakura" || a === "pink" || a === "粉") S.theme = 1;
  else if (a === "white" || a === "纯白") S.theme = 2;
  else if (a === "" ) S.theme = (S.theme + 1) % 3;
  else { line("用法: theme [ocean|sakura|white]，直接 theme 循环切换", "c-warn"); return 64; }
  applyTheme();
  line("主题已切换为 " + THEMES[S.theme].name, "c-ok");
  return 0;
};

CMD.clear = () => { out.innerHTML = ""; return 0; };
CMD.ver = () => {
  raw('<span class="c-info">AAROS</span> 发行版 · <span class="c-info">DracoKN</span> 内核 v0.1 · <span class="c-info">Draco Star</span> 2.0.0\n' +
    "  Ada × Assembly × Rust · i386 Multiboot / x86_64 UEFI\n" +
    "  github.com/Dracox-Mao/DracoKN");
  return 0;
};
CMD.logout = () => { S.ident = "user"; renderPrompt(); line("已回到 user 身份", "c-dim"); return 0; };
CMD.cd = args => {
  const p = absPath(args[0] || "/");
  if (!S.dirs[p]) { line("cd: " + p + ": 目录不存在", "c-err"); return 1; }
  S.cwd = p;
  renderPrompt();
  return 0;
};

CMD.ghost = name => {
  line("命令行: " + name + ": 命令未找到", "c-err");
  line("  试试 he 看命令列表", "c-dim");
  return 127;
};

/* ================= 执行器 ================= */
function run(cmdline) {
  const argv = cmdline.trim().split(/\s+/).filter(Boolean);
  if (!argv.length) return 0;
  const name = argv[0];
  const fn = CMD[name];
  if (!fn) { emit(name, "?", ""); return CMD.ghost(name); }
  try {
    const r = fn(argv.slice(1));
    return typeof r === "number" ? r : 0;
  } catch (e) {
    line(name + ": 内部错误 " + e.message, "c-err");
    return 70;
  }
}

/* ================= 密码输入 ================= */
let secretResolve = null;
function readSecret() {
  line("帝皇密码: ", "c-dim");
  return new Promise(res => {
    secretResolve = res;
    input.textContent = "";
    input.dataset.secret = "1";
    foot.textContent = "输入帝皇密码后按 Enter（不回显）";
  });
}

/* ================= 历史 ================= */
function pushHistory(cmd) {
  if (!cmd) return;
  if (S.history[S.history.length - 1] !== cmd) S.history.push(cmd);
  S.histIdx = S.history.length;
}

/* ================= 启动横幅 ================= */
const BOOT_LINES = [
  ["[RUST] init OK : serial(COM1 38400) + VGA(80x25)", "c-ok"],
  ["[RUST] multiboot magic = 0x2BADB002  (expect 0x2BADB002)", "c-ok"],
  ["[RUST] 12345 x 6789 = 83810205", "c-ok"],
  ["[RUST] squares 1..8 = 1 4 9 16 25 36 49 64", "c-ok"],
  ["[RUST] fibonacci: 0 1 1 2 3 5 8 13 21 34", "c-ok"],
  ["[RUST] control -> Ada (asm trampoline)", "c-dim"],
  ["[ADA]  Ada runtime online: primitives ready", "c-ok"],
  ["[ADA]  Rust returned magic: 0xAA55AA55", "c-ok"],
  ["[ADA]  ASM draco_mul32(123,456) = 561", "c-ok"],
  ["[ADA]  primes below 50 = 15", "c-ok"],
  ["[ADA]  fibonacci(12) = 144", "c-ok"],
  ["[ADA]  DracoKN kernel demo finished, idling.", "c-dim"]
];

function boot() {
  if (S.booted) return;
  S.booted = true;
  raw('<span class="banner">' +
    "  +--------------------------------------------------+\n" +
    "  | ###   ###  ####   ###   ####                     |\n" +
    "  | #   # #   # #   # #   # #                        |\n" +
    "  | ##### ##### ####  #   #  ###                     |\n" +
    "  | #   # #   # #  #  #   #     #                    |\n" +
    "  | #   # #   # #   #  ###  ####                     |\n" +
    "  +--------------------------------------------------+\n" +
    "  | DracoKN kernel v0.1   ·   Draco Star 2.0.0       |\n" +
    "  | Ada  ×  Assembly  ×  Rust                        |\n" +
    "  | i386 Multiboot   /   x86_64 UEFI Long Mode       |\n" +
    "  +--------------------------------------------------+\n" +
    "</span>");
  // 进度条
  raw('<span class="c-dim">[boot] </span><span class="c-info" id="boot-bar">░░░░░░░░░░░░░░░░░░░░</span> <span class="c-dim" id="boot-pct">0%</span>');
  const bar = $("#boot-bar"), pct = $("#boot-pct");
  let i = 0;
  const tick = () => {
    const p = Math.min(100, Math.round((i / BOOT_LINES.length) * 100));
    const cells = 20;
    const filled = Math.round((p / 100) * cells);
    if (bar) bar.textContent = "█".repeat(filled) + "░".repeat(cells - filled);
    if (pct) pct.textContent = p + "%";
    if (i >= BOOT_LINES.length) {
      if (bar) bar.textContent = "█".repeat(20) + " ✔";
      raw('\n<span class="c-dim">Draco Star 2.0.0 已就绪。输入 <b>he</b> 看命令，或 <b>ver</b> 看版本。</span>\n');
      line("提示: 未安装 fastfetch。ruto dra install fastfetch 试试？", "c-dim");
      line("");
      renderPrompt();
      term.focus();
      term.scrollTop = 0;        // 启动完把横幅滚回顶部
      return;
    }
    const b = BOOT_LINES[i++];
    line(b[0], b[1]);
    setTimeout(tick, 120);
  };
  setTimeout(tick, 300);
}

/* ================= 输入处理 ================= */
async function submit() {
  if (secretResolve !== null) {
    const val = input.textContent;
    input.textContent = "";
    delete input.dataset.secret;
    const r = secretResolve;
    secretResolve = null;
    foot.textContent = S.ident + " · " + S.cwd;
    r(val);
    renderPrompt();
    term.focus();
    return;
  }
  const cmd = input.textContent.replace(/\u00a0/g, " ").trim();
  input.textContent = "";
  term.focus();
  if (!cmd) { write('<span class="prompt-echo">' + promptHtml() + "</span>"); return; }
  echo(cmd);
  pushHistory(cmd);
  setLights("busy");                       // 执行中: 黄灯
  const t0 = Date.now();
  let r = run(cmd);
  if (r instanceof Promise) { r = await r; }
  const elapsed = Date.now() - t0;
  if (elapsed < 320) await new Promise(res => setTimeout(res, 320 - elapsed));  // 保证黄灯可见
  setLights(r !== 0 ? "err" : "idle");     // 退出码非0: 红灯; 成功: 回绿灯
  scrollDown();
}

input.addEventListener("keydown", async e => {
  if (e.key === "Enter") {
    e.preventDefault();
    await submit();
    return;
  }
  if (e.key === "ArrowUp") {
    e.preventDefault();
    if (!S.history.length) return;
    S.histIdx = Math.max(0, S.histIdx - 1);
    input.textContent = S.history[S.histIdx] || "";
    placeCaretEnd();
    return;
  }
  if (e.key === "ArrowDown") {
    e.preventDefault();
    if (!S.history.length) return;
    S.histIdx = Math.min(S.history.length, S.histIdx + 1);
    input.textContent = S.history[S.histIdx] || "";
    placeCaretEnd();
    return;
  }
  if (e.key === "c" && (e.ctrlKey || e.metaKey)) {
    e.preventDefault();
    input.textContent = "";
    line("^C", "c-dim");
    if (secretResolve) { const r = secretResolve; secretResolve = null; delete input.dataset.secret; r(null); renderPrompt(); }
    return;
  }
  if (e.key === "l" && (e.ctrlKey || e.metaKey)) {
    e.preventDefault();
    out.innerHTML = "";
    return;
  }
});

function placeCaretEnd() {
  const sel = window.getSelection();
  const range = document.createRange();
  range.selectNodeContents(input);
  range.collapse(false);
  sel.removeAllRanges();
  sel.addRange(range);
}

term.addEventListener("click", e => {
  if (e.target.closest("button")) return;
  const sel = window.getSelection();
  if (sel && String(sel).length) return;
  term.focus();
  if (!input.textContent) placeCaretEnd();
});

/* ================= 侧栏快捷 ================= */
const QUICK = ["he", "dra list --all", "ruto dra install fastfetch", "fastfetch", "ky", "dracokn", "ver", "clear"];
function renderQuick() {
  const box = $("#quick");
  box.innerHTML = "";
  QUICK.forEach(c => {
    const b = document.createElement("button");
    b.textContent = c;
    b.addEventListener("click", () => {
      echo(c);
      pushHistory(c);
      const r = run(c);
      if (r instanceof Promise) r.then(scrollDown);
    });
    box.appendChild(b);
  });
}

/* ================= 桌面外壳 ================= */
function initClock() {
  const el = $("#clock");
  if (!el) return;
  const tick = () => {
    const d = new Date();
    const p = n => String(n).padStart(2, "0");
    el.textContent = p(d.getHours()) + ":" + p(d.getMinutes());
  };
  tick();
  setInterval(tick, 1000);
}

/* 星空背景: Draco 星座连线 + 漂浮尘埃 */
function initStars() {
  const cv = $("#stars");
  if (!cv || !cv.getContext) return;
  const ctx = cv.getContext("2d");
  let W = 0, H = 0, dots = [];
  const resize = () => {
    W = cv.width = window.innerWidth;
    H = cv.height = window.innerHeight;
    dots = [];
    const n = Math.min(140, Math.round(W * H / 16000));
    for (let i = 0; i < n; i++) {
      dots.push({
        x: Math.random() * W, y: Math.random() * H,
        r: Math.random() * 1.2 + 0.3,
        a: Math.random() * 0.5 + 0.15,
        sp: Math.random() * 0.15 + 0.03,
        ph: Math.random() * Math.PI * 2
      });
    }
  };
  resize();
  window.addEventListener("resize", resize);
  // Draco 星座: 归一化坐标 (与 LOGO 点阵对应)
  const DRACO = [
    [0.12,0.50],[0.22,0.41],[0.31,0.29],[0.43,0.35],[0.46,0.46],
    [0.37,0.51],[0.52,0.50],[0.56,0.43],[0.53,0.33]
  ];
  let t0 = 0;
  const frame = ts => {
    if (ts - t0 > 33) {           // 约 30fps, 省电
      t0 = ts;
      ctx.clearRect(0, 0, W, H);
      // 尘埃
      for (const d of dots) {
        d.y -= d.sp;
        if (d.y < -4) { d.y = H + 4; d.x = Math.random() * W; }
        const tw = d.a + Math.sin((ts / 900) + d.ph) * 0.12;
        ctx.beginPath();
        ctx.fillStyle = "rgba(150,225,255," + Math.max(0, tw).toFixed(3) + ")";
        ctx.arc(d.x, d.y, d.r, 0, Math.PI * 2);
        ctx.fill();
      }
      // 天龙座连线
      ctx.strokeStyle = "rgba(84,227,255,.22)";
      ctx.lineWidth = 1;
      ctx.beginPath();
      for (let i = 0; i < DRACO.length; i++) {
        const x = DRACO[i][0] * W, y = DRACO[i][1] * H;
        if (i === 0) ctx.moveTo(x, y); else ctx.lineTo(x, y);
      }
      ctx.stroke();
      for (const [nx, ny] of DRACO) {
        const x = nx * W, y = ny * H;
        const g = ctx.createRadialGradient(x, y, 0, x, y, 14);
        g.addColorStop(0, "rgba(150,240,255,.95)");
        g.addColorStop(0.3, "rgba(84,227,255,.55)");
        g.addColorStop(1, "rgba(84,227,255,0)");
        ctx.fillStyle = g;
        ctx.beginPath(); ctx.arc(x, y, 14, 0, Math.PI * 2); ctx.fill();
        ctx.fillStyle = "#e6fcff";
        ctx.beginPath(); ctx.arc(x, y, 1.8, 0, Math.PI * 2); ctx.fill();
      }
    }
    requestAnimationFrame(frame);
  };
  requestAnimationFrame(frame);
}

/* ================= 桌面外壳: 顶栏菜单 ================= */
function initMenus() {
  const map = {
    "终端": null,            // 当前页
    "内核": "dracokn",
    "包": "dra list --all",
    "星座": "ky"
  };
  document.querySelectorAll(".menu-item").forEach(el => {
    el.style.cursor = "pointer";
    el.addEventListener("click", () => {
      const cmd = map[el.textContent.trim()];
      if (!cmd) { term.focus(); return; }
      echo(cmd);
      pushHistory(cmd);
      const r = run(cmd);
      if (r instanceof Promise) r.then(scrollDown);
      scrollDown();
      term.focus();
    });
  });
}

/* ================= 启动 ================= */
initClock();
initStars();
initMenus();
applyTheme();
renderPrompt();
renderQuick();
boot();
})();
