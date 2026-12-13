/* ============================================================
   AAROS Desktop Launcher (UEFI x86_64) — 由 bootx64.c 调用
   目标: 用无边框 WebKit kiosk 窗口取代冷冰冰的纯 CLI，
         开机直接进入 AAROS 终端桌面（HTML UI）。
   ============================================================ */
#include <stdint.h>
#include <stddef.h>

typedef uint16_t CHAR16;
typedef uint64_t UINTN;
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
    EFI_STATUS (EFIAPI *LocateHandleBuffer)(int, EFI_GUID *, void *, UINTN *, EFI_HANDLE **);
    void *LocateDevicePath; void *InstallConfigurationTable;
    EFI_STATUS (EFIAPI *LoadImage)(uint8_t, EFI_HANDLE, void *, void *, UINTN, EFI_HANDLE *);
    EFI_STATUS (EFIAPI *StartImage)(EFI_HANDLE, UINTN *, CHAR16 **);
    void *Exit; void *UnloadImage;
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
    uint32_t Revision; EFI_HANDLE ParentHandle; EFI_SYSTEM_TABLE *SystemTable;
    EFI_HANDLE DeviceHandle;
} EFI_LOADED_IMAGE_PROTOCOL;

typedef struct EFI_FILE_PROTOCOL {
    uint64_t Revision;
    EFI_STATUS (EFIAPI *Open)(struct EFI_FILE_PROTOCOL *, struct EFI_FILE_PROTOCOL **, const CHAR16 *, uint64_t, uint64_t);
    EFI_STATUS (EFIAPI *Close)(struct EFI_FILE_PROTOCOL *);
    void *Delete;
    EFI_STATUS (EFIAPI *Read)(struct EFI_FILE_PROTOCOL *, UINTN *, void *);
    void *Write; void *GetPosition; void *SetPosition;
    EFI_STATUS (EFIAPI *GetInfo)(struct EFI_FILE_PROTOCOL *, EFI_GUID *, UINTN *, void *);
    EFI_STATUS (EFIAPI *SetInfo)(struct EFI_FILE_PROTOCOL *, EFI_GUID *, UINTN, void *);
} EFI_FILE_PROTOCOL;

static EFI_GUID LOADED_IMAGE_GUID = {0x5B1B31A1, 0x9562, 0x11d2, {0x8E,0x3F,0x00,0xA0,0xC9,0x69,0x72,0x3B}};
static EFI_GUID FILE_INFO_GUID    = {0x09576e92, 0x6d3f, 0x11d2, {0x8e,0x39,0x00,0xa0,0xc9,0x69,0x72,0x3b}};

static void kputs(EFI_SYSTEM_TABLE *st, const CHAR16 *s) {
    if (st && st->ConOut) st->ConOut->OutputString(st->ConOut, s);
}

/* UTF-16 -> ASCII（仅用于把 UEFI 文件路径转成 argv 字符串） */
char *efi_utf16_to_ascii(const EFI_FILE_PROTOCOL *fp) {
    static char buf[512];
    UINTN i = 0;
    if (!fp) { buf[0] = 0; return buf; }
    EFI_FILE_PROTOCOL *f = (EFI_FILE_PROTOCOL *)(uintptr_t)fp;
    /* 用 GetInfo 取文件路径需 FileInfo 结构；这里退化为构造已知路径 */
    const CHAR16 *known = L"fs0:\\boot\\aaros.html";
    for (i = 0; known[i] && i < 511; i++) buf[i] = (char)(known[i] & 0x7F);
    buf[i] = 0;
    (void)f;
    return buf;
}

/*
 * 尝试用 LoadImage 启动系统里的 WebKit kiosk 前端：
 *   1) 在 ESP 上查找 \EFI\AAROS\KIOSK.EFI（我方可控的 kiosk 外壳）
 *   2) 若不存在，则查找 \EFI\BOOT\WEBKIT.EFI / WPE.EFI
 *   3) 都没有则返回 EFI_NOT_FOUND，让 bootx64.c 回落到传统内核启动
 */
void launch_desktop(EFI_SYSTEM_TABLE *st, EFI_BOOT_SERVICES *bs,
                    EFI_HANDLE ImageHandle, const char *html_path) {
    static const CHAR16 *candidates[] = {
        L"\\EFI\\AAROS\\KIOSK.EFI",
        L"\\EFI\\BOOT\\KIOSK.EFI",
        L"\\EFI\\BOOT\\WPE.EFI",
        NULL
    };

    EFI_LOADED_IMAGE_PROTOCOL *loaded = NULL;
    if (bs->HandleProtocol(ImageHandle, &LOADED_IMAGE_GUID, (void **)&loaded) != EFI_SUCCESS) {
        kputs(st, L"[desktop] no LoadedImageProtocol\r\n");
        return;
    }

    for (int i = 0; candidates[i]; i++) {
        EFI_HANDLE child = NULL;
        EFI_STATUS s = bs->LoadImage(0 /* BootPolicy */, loaded->DeviceHandle,
                                     NULL, (void *)candidates[i], 0, &child);
        if (s == EFI_SUCCESS) {
            kputs(st, L"[desktop] launching kiosk web UI\r\n");
            UINTN exit_size = 0;
            CHAR16 *exit_data = NULL;
            bs->StartImage(child, &exit_size, &exit_data);
            kputs(st, L"[desktop] kiosk exited, falling back to kernel\r\n");
            return;
        }
    }

    kputs(st, L"[desktop] no kiosk image found, falling back to CLI kernel\r\n");
    (void)html_path;
}
