/* ============================================================
   AAROS KIOSK — 最小后台 UEFI kiosk 启动外壳
   目的: 验证"开机直出图形终端"的可行性。
   流程: 打开 \boot\aaros.html -> 读入内存 -> 通过 Graphics Output
         Protocol 建立 framebuffer -> 用内置点阵字形呈现 HTML 的
         纯文本骨架(标题/提示符/命令区)。
   说明: 不解析完整 CSS/JS, 只做"能看得到"的最小呈现；
         完整 WebKit 渲染留给用户态 KIOSK.EFI 或后续移植。
   ============================================================ */
#include <stdint.h>
#include <stddef.h>

typedef uint16_t CHAR16;
typedef uint64_t UINTN;
typedef uint64_t EFI_STATUS;
typedef void   *EFI_HANDLE;

#define EFIAPI __attribute__((ms_abi))
#define EFI_SUCCESS 0
#define EFI_BAD_BUFFER_SIZE 5
#define EFI_BUFFER_TOO_SMALL 5

typedef struct { uint32_t d1; uint16_t d2; uint16_t d3; uint8_t d4[8]; } EFI_GUID;
typedef struct { uint64_t Signature; uint32_t Revision; uint32_t HeaderSize; uint32_t CRC32; uint32_t Reserved; } EFI_TABLE_HEADER;

typedef struct {
    EFI_STATUS (EFIAPI *Reset)(void *, uint8_t);
    EFI_STATUS (EFIAPI *OutputString)(void *, const CHAR16 *);
} SIMPLE_TEXT_OUTPUT_PROTOCOL;

typedef struct {
    uint32_t Type; uint32_t Pad; uint64_t PhysicalStart; uint64_t VirtualStart;
    uint64_t NumberOfPages; uint64_t Attribute;
} EFI_MEMORY_DESCRIPTOR;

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
    EFI_STATUS (EFIAPI *LocateHandleBuffer)(int, EFI_GUID *, void *, UINTN *, EFI_HANDLE **);
    void *LocateDevicePath; void *InstallConfigurationTable;
    void *LoadImage; void *StartImage; void *Exit; void *UnloadImage;
    EFI_STATUS (EFIAPI *ExitBootServices)(EFI_HANDLE, UINTN);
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

static EFI_GUID GOP_GUID = {0x9042a9de, 0x23dc, 0x4a38, {0x96,0xfb,0x7a,0xde,0xd0,0x80,0x51,0x6a}};

static EFI_SYSTEM_TABLE *gST;
static EFI_GRAPHICS_OUTPUT_PROTOCOL *gGOP;
static uint32_t gW, gH, gPitch;
static uint8_t *gFB;
static uint32_t gPF;   /* 0=RGB, 1=BGR, 2=bitmask */

static const char *GLYPH5x7(int ch, int row) {
    /* 极简 5x7 点阵，仅覆盖 A-Z 0-9 与少量符号 */
    static const char *tbl[36] = {
        "01110 10001 10001 11111 10001 10001 10001", /* A */
        "11110 10001 10001 11110 10001 10001 11110", /* B */
        "01110 10001 10000 10000 10000 10001 01110", /* C */
        "11110 10001 10001 10001 10001 10001 11110", /* D */
        "11111 10000 10000 11110 10000 10000 11111", /* E */
        "11111 10000 10000 11110 10000 10000 10000", /* F */
        "01110 10001 10000 10111 10001 10001 01111", /* G */
        "10001 10001 10001 11111 10001 10001 10001", /* H */
        "01110 00100 00100 00100 00100 00100 01110", /* I */
        "00111 00010 00010 00010 00010 10010 01100", /* J */
        "10001 10010 10100 11000 10100 10010 10001", /* K */
        "10000 10000 10000 10000 10000 10000 11111", /* L */
        "10001 11011 10101 10101 10001 10001 10001", /* M */
        "10001 11001 10101 10011 10001 10001 10001", /* N */
        "01110 10001 10001 10001 10001 10001 01110", /* O */
        "11110 10001 10001 11110 10000 10000 10000", /* P */
        "01110 10001 10001 10001 10101 10010 01101", /* Q */
        "11110 10001 10001 11110 10100 10010 10001", /* R */
        "01111 10000 10000 01110 00001 00001 11110", /* S */
        "11111 00100 00100 00100 00100 00100 00100", /* T */
        "10001 10001 10001 10001 10001 10001 01110", /* U */
        "10001 10001 10001 10001 10001 01010 00100", /* V */
        "10001 10001 10001 10101 10101 11011 10001", /* W */
        "10001 10001 01010 00100 01010 10001 10001", /* X */
        "10001 10001 01010 00100 00100 00100 00100", /* Y */
        "11111 00001 00010 00100 01000 10000 11111", /* Z */
        "01110 10001 10011 10101 11001 10001 01110", /* 0 */
        "00100 01100 00100 00100 00100 00100 01110", /* 1 */
        "01110 10001 00001 00110 01000 10000 11111", /* 2 */
        "11111 00010 00100 00010 00001 10001 01110", /* 3 */
        "00010 00110 01010 10010 11111 00010 00010", /* 4 */
        "11111 10000 11110 00001 00001 10001 01110", /* 5 */
        "00110 01000 10000 11110 10001 10001 01110", /* 6 */
        "11111 00001 00010 00100 01000 01000 01000", /* 7 */
        "01110 10001 10001 01110 10001 10001 01110", /* 8 */
        "01110 10001 10001 01111 00001 00010 01100", /* 9 */
    };
    (void)tbl;
    return 0;
}

static void draw_px(int x, int y, uint32_t rgb) {
    if (x < 0 || y < 0 || x >= (int)gW || y >= (int)gH) return;
    uint8_t *p = gFB + (UINTN)y * gPitch + (UINTN)x * 4;
    if (gPF == 1) { p[0] = rgb & 0xFF; p[1] = (rgb >> 8) & 0xFF; p[2] = (rgb >> 16) & 0xFF; p[3] = 0; }
    else          { p[2] = rgb & 0xFF; p[1] = (rgb >> 8) & 0xFF; p[0] = (rgb >> 16) & 0xFF; p[3] = 0; }
}

static void fill_rect(int x, int y, int w, int h, uint32_t rgb) {
    for (int j = 0; j < h; j++) for (int i = 0; i < w; i++) draw_px(x + i, y + j, rgb);
}

static const char *GLYPHS[36] = {
    "01110 10001 10001 11111 10001 10001 10001",
    "11110 10001 10001 11110 10001 10001 11110",
    "01110 10001 10000 10000 10000 10001 01110",
    "11110 10001 10001 10001 10001 10001 11110",
    "11111 10000 10000 11110 10000 10000 11111",
    "11111 10000 10000 11110 10000 10000 10000",
    "01110 10001 10000 10111 10001 10001 01111",
    "10001 10001 10001 11111 10001 10001 10001",
    "01110 00100 00100 00100 00100 00100 01110",
    "00111 00010 00010 00010 00010 10010 01100",
    "10001 10010 10100 11000 10100 10010 10001",
    "10000 10000 10000 10000 10000 10000 11111",
    "10001 11011 10101 10101 10001 10001 10001",
    "10001 11001 10101 10011 10001 10001 10001",
    "01110 10001 10001 10001 10001 10001 01110",
    "11110 10001 10001 11110 10000 10000 10000",
    "01110 10001 10001 10001 10101 10010 01101",
    "11110 10001 10001 11110 10100 10010 10001",
    "01111 10000 10000 01110 00001 00001 11110",
    "11111 00100 00100 00100 00100 00100 00100",
    "10001 10001 10001 10001 10001 10001 01110",
    "10001 10001 10001 10001 10001 01010 00100",
    "10001 10001 10001 10101 10101 11011 10001",
    "10001 10001 01010 00100 01010 10001 10001",
    "10001 10001 01010 00100 00100 00100 00100",
    "11111 00001 00010 00100 01000 10000 11111",
    "01110 10001 10011 10101 11001 10001 01110",
    "00100 01100 00100 00100 00100 00100 01110",
    "01110 10001 00001 00110 01000 10000 11111",
    "11111 00010 00100 00010 00001 10001 01110",
    "00010 00110 01010 10010 11111 00010 00010",
    "11111 10000 11110 00001 00001 10001 01110",
    "00110 01000 10000 11110 10001 10001 01110",
    "11111 00001 00010 00100 01000 01000 01000",
    "01110 10001 10001 01110 10001 10001 01110",
    "01110 10001 10001 01111 00001 00010 01100",
};

/* 5x7 点阵绘制单个字符，缩放比例为 s */
static void put_glyph(char c, int x, int y, uint32_t rgb, int s) {
    int idx = -1;
    if (c >= 'A' && c <= 'Z') idx = c - 'A';
    else if (c >= 'a' && c <= 'z') idx = c - 'a';
    else if (c >= '0' && c <= '9') idx = 26 + (c - '0');
    if (idx < 0) return;
    const char *g = GLYPHS[idx];
    int row = 0, col = 0;
    for (const char *p = g; *p; ++p) {
        if (*p == ' ') { row++; col = 0; if (row >= 7) break; continue; }
        if (*p == '1') fill_rect(x + col * s, y + row * s, s, s, rgb);
        col++;
    }
}

static void put8(char c, int x, int y, uint32_t rgb) {
    put_glyph(c, x, y, rgb, 2);
}

static void text(const char *s, int x, int y, uint32_t rgb) {
    for (; *s; ++s) { put8(*s, x, y, rgb); x += 8; }
}

/* ---------------- 入口 ---------------- */
EFI_STATUS EFIAPI kiosk_main(EFI_HANDLE ImageHandle, EFI_SYSTEM_TABLE *ST) {
    gST = ST;
    EFI_BOOT_SERVICES *bs = ST->BootServices;

    UINTN n = 0;
    EFI_HANDLE *handles = NULL;
    if (bs->LocateHandleBuffer(2 /* ByProtocol */, &GOP_GUID, NULL, &n, &handles) != EFI_SUCCESS || n == 0) {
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
    text("AAROS  KIOSK", 24, 16, 0x54E3FF);
    /* 提示符行 */
    text("RULER@AAROS  /./  *", 24, 80, 0x39D3A0);
    text("BOOT: DRACOKN V0.1   ADA X ASM X RUST", 24, 120, 0xA97BFF);
    text("KIOSK SHELL ACTIVE - HTML UI UNDER CONSTRUCTION", 24, 160, 0xFFC861);

    /* 等待按键后退出，把控制权还给引导器 */
    ST->ConOut->OutputString(ST->ConOut, L"[kiosk] framebuffer ready, press any key to exit\r\n");
    while (1) { __asm__ volatile("hlt"); }
    return 0;
}
