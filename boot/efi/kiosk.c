/* ============================================================
   AAROS KIOSK — 最小 UEFI 桌面渲染器 (HTML → 文本骨架 → framebuffer)
   流程:
     1) 用 SimpleFileSystem 打开 \boot\aaros.html 读入内存
     2) 剥 HTML: 去 <script>/<style> 块, 去标签, 压空白, 每行 ≤ 100 字符
     3) GOP 建 framebuffer, 8x8 点阵字模画 ASCII, CJK 用方块占位
     4) 顶部条 + 状态栏 + 正文滚动
   ============================================================ */
#include <stdint.h>
#include <stddef.h>

typedef uint16_t CHAR16;
typedef uint64_t UINTN;
typedef uint64_t UINT64;
typedef uint64_t EFI_STATUS;
typedef void   *EFI_HANDLE;

#define EFIAPI __attribute__((ms_abi))
#define EFI_SUCCESS 0
#define EFI_NOT_FOUND 14

typedef struct { uint32_t d1; uint16_t d2; uint16_t d3; uint8_t d4[8]; } EFI_GUID;

typedef struct {
    uint64_t Signature; uint32_t Revision; uint32_t HeaderSize;
    uint32_t CRC32; uint32_t Reserved;
} EFI_TABLE_HEADER;

typedef struct {
    EFI_STATUS (EFIAPI *Reset)(void *, uint8_t);
    EFI_STATUS (EFIAPI *OutputString)(void *, const CHAR16 *);
} SIMPLE_TEXT_OUTPUT_PROTOCOL;

typedef struct {
    EFI_TABLE_HEADER Hdr;
    void *RaiseTPL; void *RestoreTPL;
    EFI_STATUS (EFIAPI *AllocatePages)(int, int, UINTN, uint64_t *);
    EFI_STATUS (EFIAPI *FreePages)(uint64_t, UINTN);
    void *GetMemoryMap;
    EFI_STATUS (EFIAPI *AllocatePool)(int, UINTN, void **);
    EFI_STATUS (EFIAPI *FreePool)(void *);
    void *CreateEvent; void *SetTimer; void *WaitForEvent; void *SignalEvent;
    void *CloseEvent; void *CheckEvent;
    void *InstallProtocolInterface; void *ReinstallProtocolInterface; void *UninstallProtocolInterface;
    EFI_STATUS (EFIAPI *HandleProtocol)(EFI_HANDLE, EFI_GUID *, void **);
    void *Reserved;
    void *RegisterProtocolNotify;
    void *LocateHandle;                 /* 0xb0 */
    void *LocateDevicePath;             /* 0xb8 */
    void *InstallConfigurationTable;    /* 0xc0 */
    void *LoadImage;                    /* 0xc8 */
    void *StartImage;                   /* 0xd0 */
    void *Exit;                         /* 0xd8 */
    void *UnloadImage;                  /* 0xe0 */
    EFI_STATUS (EFIAPI *ExitBootServices)(EFI_HANDLE, UINTN); /* 0xe8 */
    void *GetNextMonotonicCount; void *Stall; void *SetWatchdogTimer;  /* 0xf0-0x100 */
    void *ConnectController; void *DisconnectController;               /* 0x108-0x110 */
    void *OpenProtocol; void *CloseProtocol; void *OpenProtocolInformation; /* 0x118-0x128 */
    void *ProtocolsPerHandle;           /* 0x130 */
    EFI_STATUS (EFIAPI *LocateHandleBuffer)(int, EFI_GUID *, void *, UINTN *, EFI_HANDLE **); /* 0x138 */
    void *LocateProtocol;               /* 0x140 */
    void *InstallMultipleProtocolInterfaces; void *UninstallMultipleProtocolInterfaces; /* 0x148-0x150 */
    void *CalculateCrc32; void *CopyMem; void *SetMem; void *CreateEventEx; /* 0x158-0x170 */
} EFI_BOOT_SERVICES;

typedef struct {
    EFI_TABLE_HEADER Hdr;
    CHAR16 *FirmwareVendor; uint32_t FirmwareRevision;
    EFI_HANDLE ConsoleInHandle; void *ConIn;
    EFI_HANDLE ConsoleOutHandle; SIMPLE_TEXT_OUTPUT_PROTOCOL *ConOut;
    EFI_HANDLE StandardErrorHandle; SIMPLE_TEXT_OUTPUT_PROTOCOL *StdErr;
    void *RuntimeServices;
    EFI_BOOT_SERVICES *BootServices;
} EFI_SYSTEM_TABLE;

typedef struct {
    uint32_t Version; uint32_t HorizontalResolution; uint32_t VerticalResolution;
    uint32_t PixelFormat; uint32_t PixelInformation[4];
    uint32_t PixelsPerScanLine;
} EFI_GRAPHICS_OUTPUT_MODE_INFORMATION;

typedef struct {
    uint32_t MaxMode; uint32_t Mode;
    EFI_GRAPHICS_OUTPUT_MODE_INFORMATION *Info;
    UINTN SizeOfInfo;
    uint64_t FrameBufferBase;
    UINTN FrameBufferSize;
} EFI_GRAPHICS_OUTPUT_PROTOCOL_MODE;

typedef struct {
    void *QueryMode;
    EFI_STATUS (EFIAPI *SetMode)(void *, uint32_t);
    void *Blit;
    EFI_GRAPHICS_OUTPUT_PROTOCOL_MODE *Mode;
} EFI_GRAPHICS_OUTPUT_PROTOCOL;

typedef struct {
    uint32_t Revision;
    EFI_HANDLE ParentHandle;
    EFI_SYSTEM_TABLE *SystemTable;
    EFI_HANDLE DeviceHandle;
} EFI_LOADED_IMAGE_PROTOCOL;

typedef struct EFI_FILE_PROTOCOL EFI_FILE_PROTOCOL;
struct EFI_FILE_PROTOCOL {
    uint64_t Revision;
    EFI_STATUS (EFIAPI *Open)(EFI_FILE_PROTOCOL *, EFI_FILE_PROTOCOL **, const CHAR16 *, uint64_t, uint64_t);
    EFI_STATUS (EFIAPI *Close)(EFI_FILE_PROTOCOL *);
    void *Delete;
    EFI_STATUS (EFIAPI *Read)(EFI_FILE_PROTOCOL *, UINTN *, void *);
    void *Write; void *GetPosition; void *SetPosition;
    EFI_STATUS (EFIAPI *GetInfo)(EFI_FILE_PROTOCOL *, EFI_GUID *, UINTN *, void *);
    EFI_STATUS (EFIAPI *SetInfo)(EFI_FILE_PROTOCOL *, EFI_GUID *, UINTN, void *);
};

typedef struct {
    uint64_t Revision;                       /* 0: spec field, must be present! */
    EFI_STATUS (EFIAPI *OpenVolume)(struct SIMPLE_FS_HDR *, EFI_FILE_PROTOCOL **);
} SIMPLE_FS_HDR;

typedef struct {
    uint64_t Size;
    uint32_t FileSizeLow;
    uint32_t FileSizeHigh;
} EFI_FILE_INFO_SIZE;

static EFI_GUID GOP_GUID = {0x9042a9de, 0x23dc, 0x4a38, {0x96,0xfb,0x7a,0xde,0xd0,0x80,0x51,0x6a}};
static EFI_GUID SIMPLE_FS_GUID = {0x964e5b22, 0x6459, 0x11d2, {0x8e,0x39,0x00,0xa0,0xc9,0x69,0x72,0x3b}};
static EFI_GUID FILE_INFO_GUID = {0x09576e92, 0x6d3f, 0x11d2, {0x8e,0x39,0x00,0xa0,0xc9,0x69,0x72,0x3b}};

static EFI_SYSTEM_TABLE *gST;
static EFI_GRAPHICS_OUTPUT_PROTOCOL *gGOP;
static uint32_t gW, gH, gPitch;
static uint8_t *gFB;
static uint32_t gPF;

static void draw_px(int x, int y, uint32_t rgb) {
    if (x < 0 || y < 0 || x >= (int)gW || y >= (int)gH) return;
    uint8_t *p = gFB + (UINTN)y * gPitch + (UINTN)x * 4;
    if (gPF == 1) { p[0] = rgb & 0xFF; p[1] = (rgb >> 8) & 0xFF; p[2] = (rgb >> 16) & 0xFF; p[3] = 0; }
    else          { p[2] = rgb & 0xFF; p[1] = (rgb >> 8) & 0xFF; p[0] = (rgb >> 16) & 0xFF; p[3] = 0; }
}

static void fill_rect(int x, int y, int w, int h, uint32_t rgb) {
    for (int j = 0; j < h; j++) for (int i = 0; i < w; i++) draw_px(x + i, y + j, rgb);
}

static void put_cjk(int x, int y, uint32_t rgb, int s) {
    /* 中文/宽字符：画一个 8x8 格的「字块」而不是实心方块，好看又不乱 */
    int w = 8 * s;
    fill_rect(x + w/8, y + w/8, w - w/4, s, rgb);            /* 上边 */
    fill_rect(x + w/8, y + w - w/4 - s, w - w/4, s, rgb);    /* 下边 */
    fill_rect(x + w/8, y + w/4, s, w/2, rgb);                /* 左边 */
    fill_rect(x + w - w/8 - s, y + w/4, s, w/2, rgb);        /* 右边 */
    fill_rect(x + w/4, y + w/4 + s, w/2 - s, s, rgb);        /* 内横 */
}

/* ---------------- 思源黑体 (Noto Sans CJK SC) 16x16 点阵 ---------------- */
#include "kiosk_cjk.h"

static const uint16_t *cjk_lookup(uint32_t cp) {
    int lo = 0, hi = KIOSK_CJK_N - 1;
    while (lo <= hi) {
        int mid = (lo + hi) >> 1;
        uint32_t v = KIOSK_CJK_CP[mid];
        if (v == cp) return KIOSK_CJK_BIT[mid];
        if (v < cp) lo = mid + 1; else hi = mid - 1;
    }
    return 0;
}

static void draw_glyph16(const uint16_t *bits, int x, int y, uint32_t rgb, int s) {
    for (int r = 0; r < KIOSK_CJK_GH; r++) {
        uint16_t row = bits[r];
        if (!row) continue;
        for (int c = 0; c < KIOSK_CJK_GW; c++)
            if (row & (0x8000 >> c)) fill_rect(x + c * s, y + r * s, s, s, rgb);
    }
}

/* ASCII 半角 8x16 字形: 索引 = cp - 0x20, 每行 uint8_t (bit7=最左) */
static void draw_glyph8(uint32_t cp, int x, int y, uint32_t rgb, int s) {
    if (cp < 0x20 || cp > 0x7E) return;
    const uint8_t *bits = KIOSK_ASCII_BIT[cp - 0x20];
    for (int r = 0; r < KIOSK_ASCII_GH; r++) {
        uint8_t row = bits[r];
        if (!row) continue;
        for (int c = 0; c < KIOSK_ASCII_GW; c++)
            if (row & (0x80 >> c)) fill_rect(x + c * s, y + r * s, s, s, rgb);
    }
}

/* UTF-8 解码: 返回字节数, *cp 输出码点 */
static int utf8_decode(const unsigned char *s, uint32_t *cp) {
    if (s[0] < 0x80) { *cp = s[0]; return 1; }
    if ((s[0] & 0xE0) == 0xC0 && s[1]) { *cp = ((s[0] & 0x1F) << 6) | (s[1] & 0x3F); return 2; }
    if ((s[0] & 0xF0) == 0xE0 && s[1] && s[2]) {
        *cp = ((s[0] & 0x0F) << 12) | ((s[1] & 0x3F) << 6) | (s[2] & 0x3F); return 3;
    }
    if ((s[0] & 0xF8) == 0xF0 && s[1] && s[2] && s[3]) {
        *cp = ((s[0] & 0x07) << 18) | ((s[1] & 0x3F) << 12) | ((s[2] & 0x3F) << 6) | (s[3] & 0x3F);
        return 4;
    }
    *cp = '?'; return 1;
}

/* 统一 draw_text: ASCII 走 8x16 半角表(8px), CJK 走 16x16 思源黑体表(16px)。
   两表同为 16px 高, 基线一致; 英文不再每字母占 16px 而显得稀疏。
   返回结束时的 x。 */
static int draw_text(const char *s, int x, int y, uint32_t rgb, int scale) {
    int cx = x;
    const unsigned char *p = (const unsigned char *)s;
    while (*p) {
        uint32_t cp;
        int n = utf8_decode(p, &cp);
        int adv;
        if (cp >= 0x20 && cp <= 0x7E) {          /* ASCII: 半角 8px */
            if (cp != ' ') draw_glyph8(cp, cx, y, rgb, scale);
            adv = KIOSK_ASCII_GW * scale;
        } else {                                  /* CJK / 其它: 全角 16px */
            const uint16_t *bits = cjk_lookup(cp);
            if (bits) draw_glyph16(bits, cx, y, rgb, scale);
            else if (cp >= 0x80) put_cjk(cx, y, rgb, scale);  /* 字库外: 退化方块 */
            adv = KIOSK_CJK_GW * scale;
        }
        if (cx >= (int)gW) break;
        cx += adv;
        p += n;
    }
    return cx;
}

/* 文本宽度 (像素): ASCII 8px + CJK 16px, 与 draw_text 步进严格一致 */
static int text_width(const char *s, int scale) {
    int w = 0;
    const unsigned char *p = (const unsigned char *)s;
    while (*p) {
        uint32_t cp; int k = utf8_decode(p, &cp); p += k;
        w += (cp >= 0x20 && cp <= 0x7E) ? KIOSK_ASCII_GW : KIOSK_CJK_GW;
    }
    return w * scale;
}

/* ---------------- 桌面 UI 绘制原语 ---------------- */

/* 竖直渐变 (bg 从上色过渡到下色) */
static void vgrad(int x, int y, int w, int h, uint32_t top, uint32_t bot) {
    for (int j = 0; j < h; j++) {
        int t = h > 1 ? (j * 255) / (h - 1) : 0;
        uint32_t r = ((top >> 16 & 0xFF) * (255 - t) + (bot >> 16 & 0xFF) * t) / 255;
        uint32_t g = ((top >>  8 & 0xFF) * (255 - t) + (bot >>  8 & 0xFF) * t) / 255;
        uint32_t b = ((top      & 0xFF) * (255 - t) + (bot      & 0xFF) * t) / 255;
        fill_rect(x, y + j, w, 1, (r << 16) | (g << 8) | b);
    }
}

static int isqrt_(int v) {
    int r = 0;
    while ((r + 1) * (r + 1) <= v) r++;
    return r;
}

/* 圆角矩形 (用 4 个圆角的 4 个小方块近似, 半径 r) */
static void round_rect(int x, int y, int w, int h, int r, uint32_t rgb) {
    if (r <= 0) { fill_rect(x, y, w, h, rgb); return; }
    fill_rect(x + r, y, w - 2 * r, h, rgb);
    fill_rect(x, y + r, w, h - 2 * r, rgb);
    /* 圆角: 每行按圆的弦长填 */
    for (int j = 0; j < r; j++) {
        int dy = r - j;
        int cut = r - isqrt_(r * r - dy * dy);
        fill_rect(x + cut, y + j, w - 2 * cut, 1, rgb);                 /* 上 */
        fill_rect(x + cut, y + h - 1 - j, w - 2 * cut, 1, rgb);         /* 下 */
    }
}

/* 1px 边框 (圆角矩形轮廓) */
static void round_frame(int x, int y, int w, int h, int r, uint32_t rgb) {
    round_rect(x, y, w, h, r, rgb);                /* 先整块 */
    round_rect(x + 1, y + 1, w - 2, h - 2, r > 1 ? r - 1 : 0, 0x000000); /* 挖中间 */
}

/* 发光效果: 在矩形外围再叠一圈半透明近似 (简单做法: 外扩几层低对比色) */
static void glow_rect(int x, int y, int w, int h, int r, uint32_t rgb, int spread) {
    for (int k = spread; k >= 1; k--) {
        /* 用 1/8 亮度近似 alpha */
        uint32_t g = ((rgb >> 16 & 0xFF) >> 3) << 16 |
                     ((rgb >> 8 & 0xFF) >> 3) << 8 | ((rgb & 0xFF) >> 3);
        round_rect(x - k, y - k, w + 2 * k, h + 2 * k, r + k, g);
    }
}

/* 小圆点 */
static void dot(int cx, int cy, int r, uint32_t rgb) {
    for (int j = -r; j <= r; j++)
        for (int i = -r; i <= r; i++)
            if (i * i + j * j <= r * r) draw_px(cx + i, cy + j, rgb);
}

/* 星点 (伪随机, 固定种子) */
static uint32_t gSeed = 0x1234567u;
static uint32_t rnd(void) {
    gSeed = gSeed * 1664525u + 1013904223u;
    return gSeed;
}
static void draw_stars(void) {
    gSeed = 0x515A70C7u;
    int n = ((int)gW * (int)gH) / 9000;
    if (n > 300) n = 300;
    for (int i = 0; i < n; i++) {
        int x = (int)(rnd() % (gW ? gW : 1));
        int y = (int)(rnd() % (gH ? gH : 1));
        uint32_t v = rnd();
        int bright = (int)(v & 0x3F) + 60;      /* 60..123 */
        draw_px(x, y, (uint32_t)(bright << 16) | (bright << 8) | (bright + 40 > 255 ? 255 : bright + 40));
    }
}

/* 天龙座连线 (与 LOGO 同一组归一化坐标) */
static void draw_draco(void) {
    static const int P[9][2] = {
        {12,50},{22,41},{31,29},{43,35},{46,46},
        {37,51},{52,50},{56,43},{53,33}
    };
    int px[9], py[9];
    for (int i = 0; i < 9; i++) {
        px[i] = (int)((long)gW * P[i][0] / 100);
        py[i] = (int)((long)gH * P[i][1] / 100);
    }
    for (int i = 0; i < 8; i++) {
        int x0 = px[i], y0 = py[i], x1 = px[i+1], y1 = py[i+1];
        int dx = x1 > x0 ? x1 - x0 : x0 - x1;
        int dy = y1 > y0 ? y1 - y0 : y0 - y1;
        int steps = dx > dy ? dx : dy;
        for (int t = 0; t <= steps; t++) {
            int x = x0 + (x1 - x0) * t / (steps ? steps : 1);
            int y = y0 + (y1 - y0) * t / (steps ? steps : 1);
            draw_px(x, y, 0x1D5568);
        }
    }
    for (int i = 0; i < 9; i++) {
        dot(px[i], py[i], 3, 0x2A7E9A);
        dot(px[i], py[i], 1, 0x9FF2FF);
    }
}

/* ---------------- 读 \boot\aaros.html ---------------- */
static UINTN read_aaros_html(char *out, UINTN max) {
    EFI_BOOT_SERVICES *bs = gST->BootServices;
    EFI_HANDLE *h = NULL; UINTN n = 0;
    if (bs->LocateHandleBuffer(2, &SIMPLE_FS_GUID, NULL, &n, &h) != EFI_SUCCESS || n == 0) {
        return 0;
    }
    for (UINTN i = 0; i < n; i++) {
        SIMPLE_FS_HDR *sfs = NULL;
        if (bs->HandleProtocol(h[i], &SIMPLE_FS_GUID, (void **)&sfs) != EFI_SUCCESS || !sfs) continue;
        EFI_FILE_PROTOCOL *root = NULL;
        if (sfs->OpenVolume(sfs, &root) != EFI_SUCCESS || !root) continue;

        const CHAR16 *names[2] = { L"\\boot\\aaros.html", L"\\boot\\aaros-lite.html" };
        for (int k = 0; k < 2; k++) {
            EFI_FILE_PROTOCOL *f = NULL;
            if (root->Open(root, &f, names[k], 1, 0) != EFI_SUCCESS || !f) continue;
            uint8_t fibuf[256]; UINTN sz = sizeof(fibuf);
            if (f->GetInfo(f, &FILE_INFO_GUID, &sz, fibuf) == EFI_SUCCESS) {
                UINT64 fsz = ((UINT64)*(uint32_t *)(fibuf + 12) << 32) | *(uint32_t *)(fibuf + 8);
                UINTN want = fsz < (UINT64)max ? (UINTN)fsz : max - 1;
                UINTN got = want;
                if (f->Read(f, &got, out) == EFI_SUCCESS) {
                    out[got] = 0;
                    f->Close(f);
                    return got;
                }
            }
            f->Close(f);
        }
    }
    return 0;
}

/* 找 <pre id="kiosk"> ... </pre> 段: 原文保留换行 (Kiosk 专属首屏) */
static int extract_kiosk_pre(const char *html, char *out, int max) {
    const char *p = html;
    const char *tag = "<pre id=\"kiosk\"";
    int tl = 15;
    for (int i = 0; p[i] && p[i + 1]; i++) {
        /* 跳过注释 (注释里也有 <pre id="kiosk"> 的示例文字) */
        if (p[i] == '<' && p[i + 1] == '!') {
            const char *q = p + i + 2;
            while (*q && !(q[0] == '-' && q[1] == '-' && q[2] == '>')) q++;
            if (*q) { i = (int)(q - p) + 2; continue; }
        }
        int ok = 1;
        for (int k = 0; k < tl; k++) if (p[i + k] != tag[k]) { ok = 0; break; }
        if (!ok) continue;
        /* 找到该 tag 的结束 '>' */
        const char *s = p + i + tl;
        while (*s && *s != '>') s++;
        if (!*s) break;
        s++;
        int n = 0;
        while (*s && n < max - 1) {
            if (*s == '<' && s[1] == '/' && (s[2] == 'p' || s[2] == 'P')) break;
            out[n++] = *s++;
        }
        out[n] = 0;
        return n;
    }
    return 0;
}

/* HTML → 纯文本: 去 <script>/<style> 块, 去标签, 空白压缩, 分行 */
static int ci_eq(const char *a, const char *b, int n) {
    for (int i = 0; i < n; i++) {
        char x = a[i], y = b[i];
        if (x >= 'A' && x <= 'Z') x += 32;
        if (y >= 'A' && y <= 'Z') y += 32;
        if (x != y) return 0;
    }
    return 1;
}
static int starts(const char *p, const char *tag) {
    int n = 0; while (tag[n]) n++;
    return ci_eq(p, tag, n);
}

static int html_to_lines(const char *html, char *out, int max_lines, int width) {
    int lines = 0, col = 0;
    int in_tag = 0, skip = 0;   /* skip: 0=正常 1=script 2=style */
    const char *p = html;
    char *o = out;
    int last_space = 1;
    while (*p && lines < max_lines) {
        if (skip == 0 && p[0] == '<') {
            if (starts(p, "<script")) { skip = 1; while (*p && *p != '>') p++; if (*p) p++; continue; }
            if (starts(p, "<style"))  { skip = 2; while (*p && *p != '>') p++; if (*p) p++; continue; }
            in_tag = 1; p++; continue;
        }
        if (skip) {
            if (p[0] == '<' && p[1] == '/') {
                if (skip == 1 && starts(p, "</script")) { skip = 0; while (*p && *p != '>') p++; if (*p) p++; continue; }
                if (skip == 2 && starts(p, "</style"))  { skip = 0; while (*p && *p != '>') p++; if (*p) p++; continue; }
            }
            p++;
            continue;
        }
        if (in_tag) { if (p[0] == '>') in_tag = 0; p++; continue; }

        unsigned char u = (unsigned char)*p;
        if (u == '\n' || u == '\r' || u == '\t') u = ' ';
        if (u == ' ') {
            if (last_space || col == 0) { p++; continue; }
            last_space = 1;
        } else {
            last_space = 0;
        }
        if (u >= 0x80) {
            int nb = 1;
            if ((u & 0xE0) == 0xC0) nb = 2;
            else if ((u & 0xF0) == 0xE0) nb = 3;
            else if ((u & 0xF8) == 0xF0) nb = 4;
            if (col + 2 >= width) { *o++ = '\n'; lines++; col = 0; }
            if (lines >= max_lines) break;
            for (int k = 0; k < nb && p[k]; k++) { *o++ = p[k]; }
            col += 2;
            p += nb;
        } else {
            if (col >= width) { *o++ = '\n'; lines++; col = 0; }
            if (lines >= max_lines) break;
            *o++ = (char)u;
            col++;
            p++;
        }
        if (col >= width) { *o++ = '\n'; lines++; col = 0; }
    }
    if (col > 0) { *o++ = '\n'; lines++; }
    *o = 0;
    return lines;
}

/* ---------------- 入口 ---------------- */
EFI_STATUS EFIAPI kiosk_main(EFI_HANDLE ImageHandle, EFI_SYSTEM_TABLE *ST) {
    (void)ImageHandle;
    gST = ST;
    EFI_BOOT_SERVICES *bs = ST->BootServices;

    UINTN n = 0;
    EFI_HANDLE *handles = NULL;
    if (bs->LocateHandleBuffer(2, &GOP_GUID, NULL, &n, &handles) != EFI_SUCCESS || n == 0) {
        ST->ConOut->OutputString(ST->ConOut, L"[kiosk] no GOP\r\n");
        return 1;
    }
    if (bs->HandleProtocol(handles[0], &GOP_GUID, (void **)&gGOP) != EFI_SUCCESS) {
        ST->ConOut->OutputString(ST->ConOut, L"[kiosk] GOP handle failed\r\n");
        return 1;
    }

    gW = gGOP->Mode->Info->HorizontalResolution;
    gH = gGOP->Mode->Info->VerticalResolution;
    gPitch = gGOP->Mode->Info->PixelsPerScanLine * 4;
    gFB = (uint8_t *)(uintptr_t)gGOP->Mode->FrameBufferBase;
    gPF = gGOP->Mode->Info->PixelFormat == 0 ? 0 : 1;

    int W = (int)gW, H = (int)gH;
    const int CW = KIOSK_CJK_GW;          /* 16px 一格 */

    /* 启动标记放在绘制之前：随后的全屏 vgrad 会覆盖它，不会叠在桌面上 */
    ST->ConOut->OutputString(ST->ConOut, L"[kiosk] framebuffer ready\r\n");

    /* ================= 0. 背景: 深海渐变 + 星点 + 天龙座 ================= */
    vgrad(0, 0, W, H, 0x061018, 0x02050A);
    draw_stars();
    draw_draco();

    /* ================= 1. 读 HTML (首屏文本) ================= */
    char *html = (char *)0;
    char *lines = (char *)0;
    if (bs->AllocatePages(0, 2, (4 * 1024 * 1024) / 4096, (uint64_t *)&html) != EFI_SUCCESS) {
        ST->ConOut->OutputString(ST->ConOut, L"[kiosk] alloc failed\r\n");
        return 1;
    }
    if (bs->AllocatePages(0, 2, (1024 * 1024) / 4096, (uint64_t *)&lines) != EFI_SUCCESS) {
        ST->ConOut->OutputString(ST->ConOut, L"[kiosk] alloc lines failed\r\n");
        return 1;
    }
    UINTN hsize = read_aaros_html(html, 4 * 1024 * 1024 - 1);
    int nlines = 0;
    if (hsize > 0) {
        int kn = extract_kiosk_pre(html, lines, 1024 * 1024 - 1);
        if (kn > 0) {
            char *q = lines;
            while (*q) { if (*q == '\n') nlines++; q++; }
            if (q > lines && q[-1] != '\n') nlines++;
        } else {
            nlines = html_to_lines(html, lines, 400, 60);
        }
    }

    /* ================= 2. 顶部面板 ================= */
    int BAR = 48;
    vgrad(0, 0, W, BAR, 0x0E1F31, 0x081523);
    fill_rect(0, BAR, W, 1, 0x1D3D55);

    dot(28, 24, 3, 0x54E3FF); dot(24, 31, 2, 0x7FF3FF);
    dot(33, 32, 2, 0x54E3FF); dot(29, 38, 2, 0x3FB4D8);

    int tx0 = 48;
    tx0 = draw_text("AAROS", tx0, 16, 0x7FF3FF, 1);
    draw_text("DracoKN 内核 v0.1", tx0 + 14, 16, 0x5D8199, 1);

    /* 菜单: 终端(active) / 内核 / 包 / 星座 */
    int mx = 320;
    round_rect(mx - 8, 8, 2 * CW + 16, 32, 8, 0x54E3FF);
    draw_text("终端", mx, 16, 0x04121C, 1);
    mx += 2 * CW + 16;
    draw_text("内核", mx + 8, 16, 0x5D8199, 1);
    mx += 2 * CW + 8;
    draw_text("包", mx + 8, 16, 0x5D8199, 1);
    mx += CW + 8;
    draw_text("星座", mx + 8, 16, 0x5D8199, 1);

    /* 右侧: 架构 pill + 身份 pill + 时钟 */
    if (W >= 1000) {
        int rx = W - 16;
        const char *clk = "14:00";
        draw_text(clk, rx - text_width(clk, 1), 16, 0x54E3FF, 1);
        rx -= text_width(clk, 1) + 12;
        int pw = text_width("user", 1) + 16;
        round_rect(rx - pw, 8, pw, 32, 16, 0x1A1628);
        round_frame(rx - pw, 8, pw, 32, 16, 0x6C4BB0);
        draw_text("user", rx - pw + 8, 16, 0xB597FC, 1);
        rx -= pw + 10;
        const char *arch = "i386 / x86_64 UEFI";
        int aw = text_width(arch, 1) + 16;
        round_rect(rx - aw, 8, aw, 32, 16, 0x0A2232);
        round_frame(rx - aw, 8, aw, 32, 16, 0x1E4763);
        draw_text(arch, rx - aw + 8, 16, 0x9FDCFF, 1);
    }

    /* ================= 3. 主窗口 (终端) ================= */
    int sx = 24, sy0 = BAR + 16;
    int sidew = 300;
    int mx0 = sx, my0 = sy0;
    int mw = W - sx - 24 - sidew - 16;
    int mh = H - my0 - 44;
    int mr = 12;

    glow_rect(mx0, my0, mw, mh, mr, 0x54E3FF, 3);
    round_rect(mx0, my0, mw, mh, mr, 0x0A1420);
    round_frame(mx0, my0, mw, mh, mr, 0x1D3D55);

    /* 标题栏 */
    int TH = 40;
    vgrad(mx0 + 1, my0 + 1, mw - 2, TH - 1, 0x122437, 0x0A1725);
    fill_rect(mx0 + 1, my0 + TH, mw - 2, 1, 0x1D3D55);
    dot(mx0 + 24, my0 + 20, 6, 0xFF5F7A);
    dot(mx0 + 46, my0 + 20, 6, 0xFFC861);
    dot(mx0 + 68, my0 + 20, 6, 0x39D3A0);
    draw_text("draco-star — user@AAROS: /", mx0 + 94, my0 + 12, 0xBFE6F5, 1);

    const char *bg = "Ada × 汇编 × Rust";
    int bgw = text_width(bg, 1) + 20;
    round_rect(mx0 + mw - bgw - 10, my0 + 7, bgw, 26, 13, 0x1A1628);
    round_frame(mx0 + mw - bgw - 10, my0 + 7, bgw, 26, 13, 0x6C4BB0);
    draw_text(bg, mx0 + mw - bgw, my0 + 12, 0xC6A8FF, 1);

    /* 正文 (HTML 首屏文本) */
    int ty = my0 + TH + 16;
    int tx = mx0 + 24;
    int row = 22;
    int tmax = my0 + mh - 30;
    if (nlines == 0) {
        draw_text("AAROS 桌面（ESP 上没找到 aaros.html）", tx, ty, 0xFFC861, 1);
        ty += row;
        draw_text("Ada × 汇编 × Rust  ·  DracoKN 内核", tx, ty, 0xA97BFF, 1);
    } else {
        char *p = lines;
        for (int idx = 0; idx < nlines && ty < tmax; idx++) {
            char *e = p;
            while (*e && *e != '\n') e++;
            char save = *e; *e = 0;
            if (*p) draw_text(p, tx, ty, idx == 0 ? 0x54E3FF : 0xC8E8F4, 1);
            *e = save;
            ty += row;
            if (!*e) break;
            p = e + 1;
        }
    }

    /* 窗口底栏 */
    int fy = my0 + mh - 30;
    fill_rect(mx0 + 1, fy, mw - 2, 1, 0x1D3D55);
    draw_text("就绪", mx0 + 16, fy + 7, 0x39D3A0, 1);
    draw_text("输入 he 看帮助 · ru --R 藏了东西", mx0 + 16 + 2 * CW + 10, fy + 7, 0x5D8199, 1);

    /* ================= 4. 右侧栏 ================= */
    int sxr = mx0 + mw + 16;
    int sw = sidew;
    if (sxr + sw > W - 8) sw = W - 8 - sxr;
    if (sw > 120) {
        int syy = my0;
        int pad = 14;

        /* 卡片 1: 系统 */
        int ch1 = 152;
        round_rect(sxr, syy, sw, ch1, 10, 0x081322);
        round_frame(sxr, syy, sw, ch1, 10, 0x1A3246);
        dot(sxr + 18, syy + 22, 4, 0x39D3A0);
        draw_text("系统", sxr + 30, syy + 12, 0x5D8199, 1);
        struct { const char *k, *v; } kv[] = {
            {"发行版", "AAROS"},
            {"内核",   "DracoKN v0.1"},
            {"架构",   "i386 / x86_64"},
            {"包管理", "Draco Star"}
        };
        for (int i = 0; i < 4; i++) {
            draw_text(kv[i].k, sxr + pad, syy + 42 + i * 26, 0x5D8199, 1);
            draw_text(kv[i].v, sxr + pad + 3 * CW + 8, syy + 42 + i * 26, 0xC8E8F4, 1);
        }
        syy += ch1 + 10;

        /* 卡片 2: 快捷 */
        int ch2 = 132;
        round_rect(sxr, syy, sw, ch2, 10, 0x081322);
        round_frame(sxr, syy, sw, ch2, 10, 0x1A3246);
        dot(sxr + 18, syy + 22, 4, 0x39D3A0);
        draw_text("快捷", sxr + 30, syy + 12, 0x5D8199, 1);
        static const char *qb[] = {"he", "dra link", "fastfetch", "ky", "ver", "clear"};
        int bx = sxr + pad, by = syy + 40;
        for (int i = 0; i < 6; i++) {
            int bw = text_width(qb[i], 1) + 14;
            if (bx + bw > sxr + sw - 10) { bx = sxr + pad; by += 30; }
            round_rect(bx, by, bw, 24, 7, 0x0E2233);
            round_frame(bx, by, bw, 24, 7, 0x1E4763);
            draw_text(qb[i], bx + 7, by + 2, 0x9FDCFF, 1);
            bx += bw + 6;
        }
        syy += ch2 + 10;

        /* 卡片 3: 状态 */
        int ch3 = H - 44 - syy;
        if (ch3 > 80) {
            round_rect(sxr, syy, sw, ch3, 10, 0x081322);
            round_frame(sxr, syy, sw, ch3, 10, 0x1A3246);
            dot(sxr + 18, syy + 22, 4, 0x39D3A0);
            draw_text("状态", sxr + 30, syy + 12, 0x5D8199, 1);
            static const char *nm[3] = {"CPU", "MEM", "UART"};
            int pct[3] = {18, 34, 6};
            for (int i = 0; i < 3; i++) {
                int yy = syy + 46 + i * 24;
                draw_text(nm[i], sxr + pad, yy, 0x5D8199, 1);
                int bx2 = sxr + pad + text_width(nm[i], 1) + 8, bw2 = sxr + sw - 12 - bx2;
                round_rect(bx2, yy + 5, bw2, 8, 4, 0x12283A);
                int fillw = bw2 * pct[i] / 100;
                if (fillw < 4) fillw = 4;
                round_rect(bx2, yy + 5, fillw, 8, 4, 0x39D3A0);
            }
            /* 右栏仅 300px（按 16px 字模约 17 字符），缩短以免溢出屏幕被裁 */
            draw_text("Draco Star 2.0.0", sxr + pad, syy + ch3 - 22, 0x2E5468, 1);
        }
    }

    /* ================= 5. 底部 Dock ================= */
    int dy = H - 40;
    vgrad(0, dy, W, 40, 0x0A1726, 0x050D18);
    fill_rect(0, dy, W, 1, 0x1D3D55);
    dot(26, dy + 20, 6, 0x54E3FF);
    dot(62, dy + 20, 5, 0x3A6C86);
    dot(96, dy + 20, 5, 0x3A6C86);
    dot(130, dy + 20, 5, 0x3A6C86);

    const char *ver = "AAROS · DracoKN v0.1 · Draco Star 2.0.0";
    draw_text(ver, W - 16 - text_width(ver, 1), dy + 12, 0x5D8199, 1);
    draw_text("就绪", 160, dy + 12, 0x39D3A0, 1);

    /* 注意：不要把 ConOut 提示放在这里（绘制之后）——它会盖在 framebuffer 画面上。
       启动标记已在绘制前输出；此处只保留等待循环。 */
    while (1) { __asm__ volatile("pause"); }
    return 0;
}
