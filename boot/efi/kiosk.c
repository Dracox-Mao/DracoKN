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

/* ---- 8x8 ASCII 点阵 (0x20..0x7E) ---- */
static const uint8_t FONT8[96][8] = {
    /* 0x20 */ {0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00},
    /* 0x21 ! */ {0x18,0x3C,0x3C,0x18,0x18,0x00,0x18,0x00},
    /* 0x22 " */ {0x66,0x66,0x00,0x00,0x00,0x00,0x00,0x00},
    /* 0x23 # */ {0x66,0xFF,0x66,0x66,0xFF,0x66,0x00,0x00},
    /* 0x24 $ */ {0x18,0x3E,0x60,0x3C,0x06,0x7C,0x18,0x00},
    /* 0x25 % */ {0x62,0x64,0x08,0x10,0x26,0x46,0x00,0x00},
    /* 0x26 & */ {0x3C,0x66,0x3C,0x38,0x67,0x66,0x3F,0x00},
    /* 0x27 ' */ {0x18,0x18,0x30,0x00,0x00,0x00,0x00,0x00},
    /* 0x28 ( */ {0x0C,0x18,0x30,0x30,0x30,0x18,0x0C,0x00},
    /* 0x29 ) */ {0x30,0x18,0x0C,0x0C,0x0C,0x18,0x30,0x00},
    /* 0x2A * */ {0x00,0x66,0x3C,0xFF,0x3C,0x66,0x00,0x00},
    /* 0x2B + */ {0x00,0x18,0x18,0x7E,0x18,0x18,0x00,0x00},
    /* 0x2C , */ {0x00,0x00,0x00,0x00,0x00,0x18,0x18,0x30},
    /* 0x2D - */ {0x00,0x00,0x00,0x7E,0x00,0x00,0x00,0x00},
    /* 0x2E . */ {0x00,0x00,0x00,0x00,0x00,0x18,0x18,0x00},
    /* 0x2F / */ {0x02,0x04,0x08,0x10,0x20,0x40,0x80,0x00},
    /* 0x30 0 */ {0x3C,0x66,0x6E,0x76,0x66,0x66,0x3C,0x00},
    /* 0x31 1 */ {0x18,0x38,0x18,0x18,0x18,0x18,0x7E,0x00},
    /* 0x32 2 */ {0x3C,0x66,0x06,0x1C,0x30,0x60,0x7E,0x00},
    /* 0x33 3 */ {0x3C,0x66,0x06,0x1C,0x06,0x66,0x3C,0x00},
    /* 0x34 4 */ {0x0C,0x1C,0x3C,0x6C,0x7E,0x0C,0x0C,0x00},
    /* 0x35 5 */ {0x7E,0x60,0x7C,0x06,0x06,0x66,0x3C,0x00},
    /* 0x36 6 */ {0x3C,0x60,0x7C,0x66,0x66,0x66,0x3C,0x00},
    /* 0x37 7 */ {0x7E,0x66,0x0C,0x18,0x18,0x18,0x18,0x00},
    /* 0x38 8 */ {0x3C,0x66,0x66,0x3C,0x66,0x66,0x3C,0x00},
    /* 0x39 9 */ {0x3C,0x66,0x66,0x3E,0x06,0x0C,0x38,0x00},
    /* 0x3A : */ {0x00,0x18,0x18,0x00,0x18,0x18,0x00,0x00},
    /* 0x3B ; */ {0x00,0x18,0x18,0x00,0x18,0x18,0x30,0x00},
    /* 0x3C < */ {0x0C,0x18,0x30,0x60,0x30,0x18,0x0C,0x00},
    /* 0x3D = */ {0x00,0x00,0x7E,0x00,0x7E,0x00,0x00,0x00},
    /* 0x3E > */ {0x30,0x18,0x0C,0x06,0x0C,0x18,0x30,0x00},
    /* 0x3F ? */ {0x3C,0x66,0x06,0x0C,0x18,0x00,0x18,0x00},
    /* 0x40 @ */ {0x3C,0x66,0x6E,0x6E,0x60,0x66,0x3C,0x00},
    /* A */ {0x18,0x3C,0x66,0x66,0x7E,0x66,0x66,0x00},
    /* B */ {0x7C,0x66,0x66,0x7C,0x66,0x66,0x7C,0x00},
    /* C */ {0x3C,0x66,0x60,0x60,0x60,0x66,0x3C,0x00},
    /* D */ {0x78,0x6C,0x66,0x66,0x66,0x6C,0x78,0x00},
    /* E */ {0x7E,0x60,0x60,0x7C,0x60,0x60,0x7E,0x00},
    /* F */ {0x7E,0x60,0x60,0x7C,0x60,0x60,0x60,0x00},
    /* G */ {0x3C,0x66,0x60,0x6E,0x66,0x66,0x3E,0x00},
    /* H */ {0x66,0x66,0x66,0x7E,0x66,0x66,0x66,0x00},
    /* I */ {0x3C,0x18,0x18,0x18,0x18,0x18,0x3C,0x00},
    /* J */ {0x0E,0x06,0x06,0x06,0x06,0x66,0x3C,0x00},
    /* K */ {0x66,0x6C,0x78,0x70,0x78,0x6C,0x66,0x00},
    /* L */ {0x60,0x60,0x60,0x60,0x60,0x60,0x7E,0x00},
    /* M */ {0x63,0x77,0x7F,0x6B,0x63,0x63,0x63,0x00},
    /* N */ {0x66,0x76,0x7E,0x7E,0x6E,0x66,0x66,0x00},
    /* O */ {0x3C,0x66,0x66,0x66,0x66,0x66,0x3C,0x00},
    /* P */ {0x7C,0x66,0x66,0x7C,0x60,0x60,0x60,0x00},
    /* Q */ {0x3C,0x66,0x66,0x66,0x6E,0x66,0x3E,0x00},
    /* R */ {0x7C,0x66,0x66,0x7C,0x6C,0x66,0x66,0x00},
    /* S */ {0x3C,0x66,0x60,0x3C,0x06,0x66,0x3C,0x00},
    /* T */ {0x7E,0x18,0x18,0x18,0x18,0x18,0x18,0x00},
    /* U */ {0x66,0x66,0x66,0x66,0x66,0x66,0x3C,0x00},
    /* V */ {0x66,0x66,0x66,0x66,0x66,0x3C,0x18,0x00},
    /* W */ {0x63,0x63,0x63,0x6B,0x7F,0x77,0x63,0x00},
    /* X */ {0x66,0x66,0x3C,0x18,0x3C,0x66,0x66,0x00},
    /* Y */ {0x66,0x66,0x66,0x3C,0x18,0x18,0x18,0x00},
    /* Z */ {0x7E,0x06,0x0C,0x18,0x30,0x60,0x7E,0x00},
    /* 0x5B [ */ {0x3C,0x30,0x30,0x30,0x30,0x30,0x3C,0x00},
    /* 0x5C \ */ {0x80,0x40,0x20,0x10,0x08,0x04,0x02,0x00},
    /* 0x5D ] */ {0x3C,0x0C,0x0C,0x0C,0x0C,0x0C,0x3C,0x00},
    /* 0x5E ^ */ {0x18,0x3C,0x66,0x00,0x00,0x00,0x00,0x00},
    /* 0x5F _ */ {0x00,0x00,0x00,0x00,0x00,0x00,0x00,0xFF},
    /* 0x60 ` */ {0x30,0x18,0x0C,0x00,0x00,0x00,0x00,0x00},
    /* a */ {0x00,0x00,0x3C,0x06,0x3E,0x66,0x3E,0x00},
    /* b */ {0x60,0x60,0x7C,0x66,0x66,0x66,0x7C,0x00},
    /* c */ {0x00,0x00,0x3C,0x60,0x60,0x60,0x3C,0x00},
    /* d */ {0x06,0x06,0x3E,0x66,0x66,0x66,0x3E,0x00},
    /* e */ {0x00,0x00,0x3C,0x66,0x7E,0x60,0x3C,0x00},
    /* f */ {0x1C,0x30,0x7C,0x30,0x30,0x30,0x30,0x00},
    /* g */ {0x00,0x00,0x3E,0x66,0x66,0x3E,0x06,0x3C},
    /* h */ {0x60,0x60,0x7C,0x66,0x66,0x66,0x66,0x00},
    /* i */ {0x18,0x00,0x18,0x18,0x18,0x18,0x18,0x00},
    /* j */ {0x0C,0x00,0x0C,0x0C,0x0C,0x0C,0x0C,0x78},
    /* k */ {0x60,0x60,0x66,0x6C,0x78,0x6C,0x66,0x00},
    /* l */ {0x38,0x18,0x18,0x18,0x18,0x18,0x3C,0x00},
    /* m */ {0x00,0x00,0x66,0x7F,0x7F,0x6B,0x63,0x00},
    /* n */ {0x00,0x00,0x7C,0x66,0x66,0x66,0x66,0x00},
    /* o */ {0x00,0x00,0x3C,0x66,0x66,0x66,0x3C,0x00},
    /* p */ {0x00,0x00,0x7C,0x66,0x66,0x7C,0x60,0x60},
    /* q */ {0x00,0x00,0x3E,0x66,0x66,0x3E,0x06,0x06},
    /* r */ {0x00,0x00,0x7C,0x66,0x60,0x60,0x60,0x00},
    /* s */ {0x00,0x00,0x3E,0x60,0x3C,0x06,0x7C,0x00},
    /* t */ {0x30,0x30,0x7C,0x30,0x30,0x30,0x1C,0x00},
    /* u */ {0x00,0x00,0x66,0x66,0x66,0x66,0x3E,0x00},
    /* v */ {0x00,0x00,0x66,0x66,0x66,0x3C,0x18,0x00},
    /* w */ {0x00,0x00,0x63,0x6B,0x7F,0x7F,0x36,0x00},
    /* x */ {0x00,0x00,0x66,0x3C,0x18,0x3C,0x66,0x00},
    /* y */ {0x00,0x00,0x66,0x66,0x66,0x3E,0x06,0x3C},
    /* z */ {0x00,0x00,0x7E,0x0C,0x18,0x30,0x7E,0x00},
    /* 0x7B { */ {0x0E,0x18,0x18,0x70,0x18,0x18,0x0E,0x00},
    /* 0x7C | */ {0x18,0x18,0x18,0x18,0x18,0x18,0x18,0x00},
    /* 0x7D } */ {0x70,0x18,0x18,0x0E,0x18,0x18,0x70,0x00},
    /* 0x7E ~ */ {0x76,0xDC,0x00,0x00,0x00,0x00,0x00,0x00},
};

static void put_ascii(char c, int x, int y, uint32_t rgb, int s) {
    unsigned char u = (unsigned char)c;
    if (u < 0x20 || u > 0x7E) return;
    const uint8_t *g = FONT8[u - 32];
    for (int r = 0; r < 8; r++) {
        uint8_t bits = g[r];
        for (int col = 0; col < 8; col++)
            if (bits & (0x80 >> col)) fill_rect(x + col * s, y + r * s, s, s, rgb);
    }
}

static void put_cjk(int x, int y, uint32_t rgb, int s) {
    fill_rect(x + s, y + s, 6 * s, 6 * s, rgb);
}

static int draw_text(const char *s, int x, int y, uint32_t rgb, int scale) {
    int cx = x;
    while (*s && cx < (int)gW - 8 * scale) {
        unsigned char u = (unsigned char)*s;
        if (u >= 0x80) {
            put_cjk(cx, y, rgb, scale);
            cx += 8 * scale;
            s++;
            if (*s) s++;
            continue;
        }
        put_ascii((char)u, cx, y, rgb, scale);
        cx += 8 * scale;
        s++;
    }
    return cx;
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

    /* 深海背景 */
    fill_rect(0, 0, (int)gW, (int)gH, 0x050A12);
    /* 顶部条 */
    fill_rect(0, 0, (int)gW, 40, 0x0A1726);
    draw_text("AAROS  KIOSK  -  HTML RENDERER", 24, 12, 0x54E3FF, 1);
    fill_rect(0, 40, (int)gW, 2, 0x1D3D55);

    /* 读 HTML 并剥成文本行 */
    char *html = (char *)0;
    char *lines = (char *)0;
    UINTN hsize = 0;
    UINTN pages = 0;
    if (bs->AllocatePages(0, 2, (4 * 1024 * 1024) / 4096, (uint64_t *)&html) != EFI_SUCCESS) {
        ST->ConOut->OutputString(ST->ConOut, L"[kiosk] alloc failed\r\n");
        return 1;
    }
    if (bs->AllocatePages(0, 2, (1024 * 1024) / 4096, (uint64_t *)&lines) != EFI_SUCCESS) {
        ST->ConOut->OutputString(ST->ConOut, L"[kiosk] alloc lines failed\r\n");
        return 1;
    }
    hsize = read_aaros_html(html, 4 * 1024 * 1024 - 1);
    (void)pages;

    int nlines = 0;
    if (hsize > 0) {
        nlines = html_to_lines(html, lines, 400, 100);
    }

    /* 正文区: y=60 起, 每行 12 像素, 字号 scale=1 (8x8) */
    int y = 60;
    if (nlines == 0) {
        draw_text("AAROS desktop (no aaros.html found; builtin screen)", 24, y, 0xFFC861, 1);
        y += 16;
        draw_text("Ada x Assembly x Rust  -  DracoKN kernel", 24, y, 0xA97BFF, 1);
    } else {
        char *p = lines;
        int idx = 0;
        while (*p && y < (int)gH - 30 && idx < nlines) {
            /* 取一行 */
            char *e = p;
            while (*e && *e != '\n') e++;
            char save = *e; *e = 0;
            if (*p) draw_text(p, 24, y, idx == 0 ? 0x54E3FF : 0xC8E8F4, 1);
            *e = save;
            y += 12;
            idx++;
            p = *e ? e + 1 : e;
        }
    }

    /* 状态栏 */
    fill_rect(0, (int)gH - 24, (int)gW, 24, 0x0A1726);
    draw_text("READY   /./  *        dra ins-desktop  |  rollback-desktop", 16, (int)gH - 18, 0x39D3A0, 1);

    ST->ConOut->OutputString(ST->ConOut, L"[kiosk] framebuffer ready, press any key to exit\r\n");
    while (1) { __asm__ volatile("pause"); }
    return 0;
}
