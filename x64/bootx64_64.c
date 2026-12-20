// ============================================================
//  DracoKN x64 - x64/bootx64_64.c
//  UEFI x86_64 Bootloader -> loads \boot\dracokn64.bin (ELF64)
//  and JUMPS DIRECTLY in Long Mode to the 64-bit entry point.
//
//  Difference from original bootx64.c:
//    * Parses Elf64_Ehdr / Elf64_Phdr (not ELF32)
//    * Does NOT exit Long Mode (no tramp32, no GDT downgrade)
//    * Passes rdi=0xAA64AA64 (magic), rsi=mbi, then jmp entry64
//  UEFI firmware already established Long Mode + paging + 64-bit GDT;
//  the kernel inherits them directly.
// ============================================================

#include <stdint.h>
#include <stddef.h>

typedef uint16_t CHAR16;
typedef uint64_t UINTN;
typedef uint64_t EFI_STATUS;
typedef void*    EFI_HANDLE;

#define EFIAPI __attribute__((ms_abi))
#define EFI_SUCCESS 0

typedef struct { uint32_t Data1; uint16_t Data2; uint16_t Data3; uint8_t Data4[8]; } EFI_GUID;
typedef struct {
    uint64_t Signature; uint32_t Revision; uint32_t HeaderSize; uint32_t CRC32; uint32_t Reserved;
} EFI_TABLE_HEADER;
typedef struct {
    EFI_STATUS (EFIAPI *Reset)(void *This, uint8_t ExtendedVerification);
    EFI_STATUS (EFIAPI *OutputString)(void *This, const CHAR16 *String);
} SIMPLE_TEXT_OUTPUT_PROTOCOL;
typedef struct {
    uint32_t Type; uint64_t PhysicalStart; uint64_t VirtualStart;
    uint64_t NumberOfPages; uint64_t Attribute;
} EFI_MEMORY_DESCRIPTOR;
typedef struct {
    EFI_TABLE_HEADER Hdr;
    void *RaiseTPL; void *RestoreTPL;
    EFI_STATUS (EFIAPI *AllocatePages)(int Type, int MemoryType, UINTN Pages, uint64_t *Memory);
    EFI_STATUS (EFIAPI *FreePages)(uint64_t Memory, UINTN Pages);
    EFI_STATUS (EFIAPI *GetMemoryMap)(UINTN *MemoryMapSize, void *MemoryMap, UINTN *MapKey, UINTN *DescriptorSize, uint32_t *DescriptorVersion);
    EFI_STATUS (EFIAPI *AllocatePool)(int PoolType, UINTN Size, void **Buffer);
    EFI_STATUS (EFIAPI *FreePool)(void *Buffer);
    void *CreateEvent; void *SetTimer; void *WaitForEvent; void *SignalEvent; void *CloseEvent; void *CheckEvent;
    void *InstallProtocolInterface; void *ReinstallProtocolInterface; void *UninstallProtocolInterface;
    EFI_STATUS (EFIAPI *HandleProtocol)(EFI_HANDLE Handle, EFI_GUID *Protocol, void **Interface);
    void *Reserved;
    void *RegisterProtocolNotify; void *LocateHandle; void *LocateDevicePath; void *InstallConfigurationTable;
    EFI_STATUS (EFIAPI *LoadImage)(uint32_t BootPolicy, EFI_HANDLE ParentImageHandle,
                                   void *DevicePath, void *SourceBuffer, UINTN SourceSize,
                                   EFI_HANDLE *ImageHandle);
    EFI_STATUS (EFIAPI *StartImage)(EFI_HANDLE ImageHandle, UINTN *ExitDataSize, CHAR16 **ExitData);
    void *Exit; void *UnloadImage;
    EFI_STATUS (EFIAPI *ExitBootServices)(EFI_HANDLE ImageHandle, UINTN MapKey);
    void *GetNextMonotonicCount; void *Stall; void *SetWatchdogTimer;          /* 0xf0-0x100 */
    void *ConnectController; void *DisconnectController;                       /* 0x108-0x110 */
    void *OpenProtocol; void *CloseProtocol; void *OpenProtocolInformation;    /* 0x118-0x128 */
    void *ProtocolsPerHandle;                                                  /* 0x130 */
    EFI_STATUS (EFIAPI *LocateHandleBuffer)(int, EFI_GUID *, void *, UINTN *, EFI_HANDLE **); /* 0x138 */
} EFI_BOOT_SERVICES;
typedef struct {
    EFI_TABLE_HEADER Hdr;
    CHAR16 *FirmwareVendor; uint32_t FirmwareRevision;
    EFI_HANDLE ConsoleInHandle; void *ConIn;
    EFI_HANDLE ConsoleOutHandle; SIMPLE_TEXT_OUTPUT_PROTOCOL *ConOut;
    EFI_HANDLE StandardErrorHandle; SIMPLE_TEXT_OUTPUT_PROTOCOL *StdErr;
    void *RuntimeServices; EFI_BOOT_SERVICES *BootServices;
} EFI_SYSTEM_TABLE;
typedef struct {
    uint32_t Revision; EFI_HANDLE ParentHandle; EFI_SYSTEM_TABLE *SystemTable; EFI_HANDLE DeviceHandle;
} EFI_LOADED_IMAGE_PROTOCOL;
typedef struct EFI_FILE_PROTOCOL {
    uint64_t Revision;
    EFI_STATUS (EFIAPI *Open)(struct EFI_FILE_PROTOCOL *This, struct EFI_FILE_PROTOCOL **NewHandle, const CHAR16 *FileName, uint64_t OpenMode, uint64_t Attributes);
    EFI_STATUS (EFIAPI *Close)(struct EFI_FILE_PROTOCOL *This);
    void *Delete;
    EFI_STATUS (EFIAPI *Read)(struct EFI_FILE_PROTOCOL *This, UINTN *BufferSize, void *Buffer);
    void *Write; void *GetPosition; void *SetPosition;
    EFI_STATUS (EFIAPI *GetInfo)(struct EFI_FILE_PROTOCOL *This, EFI_GUID *InformationType, UINTN *BufferSize, void *Buffer);
} EFI_FILE_PROTOCOL;
typedef struct {
    uint64_t Revision;
    EFI_STATUS (EFIAPI *OpenVolume)(void *This, EFI_FILE_PROTOCOL **Root);
} EFI_SIMPLE_FILE_SYSTEM_PROTOCOL;

/* ---- Graphics Output Protocol (GOP) ---- */
typedef struct {
    uint32_t Version; uint32_t HorizontalResolution; uint32_t VerticalResolution;
    uint32_t PixelFormat; uint32_t PixelInformation[4]; uint32_t PixelsPerScanLine;
} GOP_MODE_INFO;
typedef struct {
    uint32_t MaxMode; uint32_t Mode; GOP_MODE_INFO *Info;
    UINTN SizeOfInfo; uint64_t FrameBufferBase; UINTN FrameBufferSize;
} GOP_MODE;
typedef struct {
    void *QueryMode;
    EFI_STATUS (EFIAPI *SetMode)(void *, uint32_t);
    void *Blit;
    GOP_MODE *Mode;
} GOP_PROTOCOL;

/* ---- 传给内核的 boot-info (放在 mbi 页 0x7000) ----
   内核 Rust 侧 struct BootInfo 必须与此布局完全一致 */
typedef struct {
    uint32_t magic;          /* 0xAA640001 标识扩展 boot-info */
    uint32_t version;
    uint64_t fb_base;        /* GOP framebuffer 物理基址 */
    uint32_t fb_width;
    uint32_t fb_height;
    uint32_t fb_pitch;       /* 每扫描行字节数 */
    uint32_t fb_pixelformat; /* 0=RGB, 1=BGR */
    uint64_t html_base;      /* HTML 文本缓冲区物理地址 */
    uint32_t html_size;      /* HTML 字节数 */
    uint32_t reserved;
} DRACO_BOOT_INFO;

static EFI_GUID LOADED_IMAGE_GUID = {0x5B1B31A1, 0x9562, 0x11d2, {0x8E,0x3F,0x00,0xA0,0xC9,0x69,0x72,0x3B}};
static EFI_GUID SIMPLE_FS_GUID    = {0x964e5b22, 0x6459, 0x11d2, {0x8e,0x39,0x00,0xa0,0xc9,0x69,0x72,0x3b}};
static EFI_GUID FILE_INFO_GUID    = {0x09576e92, 0x6d3f, 0x11d2, {0x8e,0x39,0x00,0xa0,0xc9,0x69,0x72,0x3b}};
static EFI_GUID GOP_GUID          = {0x9042a9de, 0x23dc, 0x4a38, {0x96,0xfb,0x7a,0xde,0xd0,0x80,0x51,0x6a}};

// ---------------- ELF64 ----------------
typedef struct {
    uint8_t  e_ident[16];
    uint16_t e_type;
    uint16_t e_machine;
    uint32_t e_version;
    uint64_t e_entry;
    uint64_t e_phoff;
    uint64_t e_shoff;
    uint32_t e_flags;
    uint16_t e_ehsize;
    uint16_t e_phentsize;
    uint16_t e_phnum;
    uint16_t e_shentsize;
    uint16_t e_shnum;
    uint16_t e_shstrndx;
} __attribute__((packed)) Elf64_Ehdr;

typedef struct {
    uint32_t p_type;
    uint32_t p_flags;
    uint64_t p_offset;
    uint64_t p_vaddr;
    uint64_t p_paddr;
    uint64_t p_filesz;
    uint64_t p_memsz;
    uint64_t p_align;
} __attribute__((packed)) Elf64_Phdr;

static void puts16(EFI_SYSTEM_TABLE *st, const CHAR16 *s) { st->ConOut->OutputString(st->ConOut, s); }
static void kmemcpy(void *dst, const void *src, UINTN n) {
    uint8_t *d=(uint8_t*)dst; const uint8_t *s=(const uint8_t*)src;
    for (UINTN i=0;i<n;i++) d[i]=s[i];
}
static void kmemset(void *dst, uint8_t v, UINTN n) { uint8_t *d=(uint8_t*)dst; for (UINTN i=0;i<n;i++) d[i]=v; }

// noinline: jump to the 64-bit kernel entry in Long Mode.
//   rdi = magic (0xAA64AA64), rsi = mbi pointer, then jmp entry.
__attribute__((noinline)) static void jump_to_kernel64(uint64_t entry, uint64_t mbi) {
    __asm__ volatile(
        "mov $0xAA64AA64, %%rdi\n"
        "mov %1, %%rsi\n"
        "jmp *%0\n"
        :
        : "r"(entry), "r"(mbi)
        : "rdi", "rsi", "memory"
    );
}

/* ---- 可选桌面: 在 ESP 上找 \EFI\AAROS\KIOSK.EFI 并运行 ----
   成功启动 → KIOSK 占屏 (按键退出); 退出后继续走内核 (干净回落 CLI)。
   找不到/加载失败 → 直接返回, 不打扰内核启动。 */
static int try_launch_kiosk(EFI_SYSTEM_TABLE *st, EFI_BOOT_SERVICES *bs,
                            EFI_HANDLE image_handle,
                            EFI_SIMPLE_FILE_SYSTEM_PROTOCOL *fs) {
    static const CHAR16 *cands[2] = { L"\\EFI\\AAROS\\KIOSK.EFI", L"\\EFI\\BOOT\\KIOSK.EFI" };
    for (int c = 0; c < 2; c++) {
        EFI_FILE_PROTOCOL *root = NULL;
        if (fs->OpenVolume(fs, &root) != EFI_SUCCESS || !root) return 0;
        EFI_FILE_PROTOCOL *k = NULL;
        if (root->Open(root, &k, cands[c], 1, 0) != EFI_SUCCESS || !k) { root->Close(root); continue; }
        uint8_t fi[256]; UINTN fi_sz = sizeof(fi);
        if (k->GetInfo(k, &FILE_INFO_GUID, &fi_sz, fi) != EFI_SUCCESS) { k->Close(k); root->Close(root); continue; }
        uint64_t fsz = *(uint64_t *)(fi + 8);
        void *buf = NULL;
        if (fsz == 0 || bs->AllocatePool(2, (UINTN)fsz, &buf) != EFI_SUCCESS || !buf) {
            k->Close(k); root->Close(root); continue;
        }
        UINTN got = (UINTN)fsz;
        EFI_STATUS rr = k->Read(k, &got, buf);
        k->Close(k); root->Close(root);
        if (rr != EFI_SUCCESS) { bs->FreePool(buf); continue; }

        EFI_HANDLE child = NULL;
        EFI_STATUS ls = bs->LoadImage(0 /* BootPolicy */, image_handle, NULL, buf, got, &child);
        if (ls == EFI_SUCCESS) {
            puts16(st, L"[desktop] launching AAROS kiosk UI (\\EFI\\AAROS\\KIOSK.EFI)\r\n");
            UINTN ex_sz = 0; CHAR16 *ex_data = NULL;
            bs->StartImage(child, &ex_sz, &ex_data);
            puts16(st, L"[desktop] kiosk exited, falling back to ELF64 kernel\r\n");
            bs->FreePool(buf);
            return 1;
        }
        bs->FreePool(buf);
    }
    return 0;
}

EFI_STATUS EFIAPI efi_main(EFI_HANDLE ImageHandle, EFI_SYSTEM_TABLE *SystemTable) {
    EFI_BOOT_SERVICES *bs = SystemTable->BootServices;
    puts16(SystemTable, L"DracoKN UEFI Bootloader (x86_64 -> ELF64 Long Mode)\r\n");

    EFI_LOADED_IMAGE_PROTOCOL *loaded = NULL;
    if (bs->HandleProtocol(ImageHandle, &LOADED_IMAGE_GUID, (void**)&loaded) != EFI_SUCCESS) {
        puts16(SystemTable, L"ERR: LoadedImageProtocol\r\n"); for(;;) __asm__("hlt");
    }
    EFI_SIMPLE_FILE_SYSTEM_PROTOCOL *fs = NULL;
    if (bs->HandleProtocol(loaded->DeviceHandle, &SIMPLE_FS_GUID, (void**)&fs) != EFI_SUCCESS) {
        puts16(SystemTable, L"ERR: SimpleFileSystem\r\n"); for(;;) __asm__("hlt");
    }
    /* 有桌面就先跑桌面 (KIOSK.EFI)；KIOSK 退出/不存在 → 继续加载 ELF64 内核 */
    try_launch_kiosk(SystemTable, bs, ImageHandle, fs);
    EFI_FILE_PROTOCOL *root = NULL;
    if (fs->OpenVolume(fs, &root) != EFI_SUCCESS) {
        puts16(SystemTable, L"ERR: OpenVolume\r\n"); for(;;) __asm__("hlt");
    }

    EFI_FILE_PROTOCOL *kfile = NULL;
    if (root->Open(root, &kfile, L"\\boot\\dracokn64.bin", 1, 0) != EFI_SUCCESS) {
        puts16(SystemTable, L"ERR: cannot open \\boot\\dracokn64.bin\r\n"); for(;;) __asm__("hlt");
    }
    uint8_t info_buf[256]; UINTN info_sz = sizeof(info_buf);
    if (kfile->GetInfo(kfile, &FILE_INFO_GUID, &info_sz, info_buf) != EFI_SUCCESS) {
        puts16(SystemTable, L"ERR: GetInfo\r\n"); for(;;) __asm__("hlt");
    }
    uint64_t file_size = *(uint64_t*)(info_buf + 8);
    void *kbuf = NULL;
    if (bs->AllocatePool(2, (UINTN)file_size, &kbuf) != EFI_SUCCESS) {
        puts16(SystemTable, L"ERR: AllocatePool\r\n"); for(;;) __asm__("hlt");
    }
    UINTN read_sz = (UINTN)file_size;
    if (kfile->Read(kfile, &read_sz, kbuf) != EFI_SUCCESS) {
        puts16(SystemTable, L"ERR: Read kernel\r\n"); for(;;) __asm__("hlt");
    }
    kfile->Close(kfile); root->Close(root);

    Elf64_Ehdr *eh = (Elf64_Ehdr*)kbuf;
    if (eh->e_ident[0]!=0x7F || eh->e_ident[1]!='E' || eh->e_ident[2]!='L' || eh->e_ident[3]!='F') {
        puts16(SystemTable, L"ERR: invalid ELF64 header\r\n"); for(;;) __asm__("hlt");
    }
    if (eh->e_ident[4] != 2) { puts16(SystemTable, L"ERR: not ELF64 class\r\n"); for(;;) __asm__("hlt"); }

    puts16(SystemTable, L"Kernel loaded (ELF64). Staying in Long Mode...\r\n");

    // Pre-allocate 4 MiB at 0x100000 for kernel PT_LOAD segments (before ExitBootServices)
    uint64_t kern_addr = 0x00100000;
    bs->AllocatePages(2 /* AllocateAddress */, 2 /* EfiLoaderData */, 1024, &kern_addr);

    // Allocate one page for a minimal boot-info block (mbi)
    uint64_t mbi_addr = 0x7000;
    bs->AllocatePages(2, 2, 1, &mbi_addr);

    // ---- Query GOP framebuffer (boot services still alive) ----
    uint64_t fb_base = 0; uint32_t fb_w = 0, fb_h = 0, fb_pitch = 0, fb_pf = 0;
    UINTN gop_n = 0; EFI_HANDLE *gop_h = NULL;
    if (bs->LocateHandleBuffer(2, &GOP_GUID, NULL, &gop_n, &gop_h) == EFI_SUCCESS && gop_n > 0) {
        GOP_PROTOCOL *gop = NULL;
        if (bs->HandleProtocol(gop_h[0], &GOP_GUID, (void **)&gop) == EFI_SUCCESS && gop) {
            fb_w = gop->Mode->Info->HorizontalResolution;
            fb_h = gop->Mode->Info->VerticalResolution;
            fb_pitch = gop->Mode->Info->PixelsPerScanLine * 4;
            fb_pf = gop->Mode->Info->PixelFormat == 0 ? 0 : 1;
            fb_base = gop->Mode->FrameBufferBase;
        }
    }

    // ---- Read \boot\aaros-control.html into memory (for kernel HTML control panel) ----
    uint64_t html_base = 0; uint32_t html_size = 0;
    EFI_FILE_PROTOCOL *ctrl_root = NULL;
    if (fs->OpenVolume(fs, &ctrl_root) == EFI_SUCCESS && ctrl_root) {
        EFI_FILE_PROTOCOL *hfile = NULL;
        if (ctrl_root->Open(ctrl_root, &hfile, L"\\boot\\aaros-control.html", 1, 0) == EFI_SUCCESS && hfile) {
            uint8_t hinfo[256]; UINTN hinfo_sz = sizeof(hinfo);
            if (hfile->GetInfo(hfile, &FILE_INFO_GUID, &hinfo_sz, hinfo) == EFI_SUCCESS) {
                uint64_t hsz = *(uint64_t *)(hinfo + 8);
                void *hbuf = NULL;
                if (hsz > 0 && hsz < (1u << 20) && bs->AllocatePool(2, (UINTN)hsz + 1, &hbuf) == EFI_SUCCESS) {
                    UINTN hread = (UINTN)hsz;
                    if (hfile->Read(hfile, &hread, hbuf) == EFI_SUCCESS) {
                        ((uint8_t *)hbuf)[hread] = 0;
                        html_base = (uint64_t)(uintptr_t)hbuf;
                        html_size = (uint32_t)hread;
                    }
                }
            }
            hfile->Close(hfile);
        }
        ctrl_root->Close(ctrl_root);
    }

    // GetMemoryMap & ExitBootServices
    UINTN mmap_sz=0, map_key=0, desc_sz=0; uint32_t desc_ver=0;
    uint8_t mmap_buf[16384];
    for (int tries=0; tries<5; tries++) {
        mmap_sz = sizeof(mmap_buf);
        if (bs->GetMemoryMap(&mmap_sz, mmap_buf, &map_key, &desc_sz, &desc_ver) == EFI_SUCCESS) {
            if (bs->ExitBootServices(ImageHandle, map_key) == EFI_SUCCESS) break;
        }
    }
    __asm__ volatile("cli");

    // Fill extended boot-info (layout must match Rust struct BootInfo)
    DRACO_BOOT_INFO *boot_info = (DRACO_BOOT_INFO *)(uintptr_t)mbi_addr;
    boot_info->magic          = 0xAA640001;
    boot_info->version        = 1;
    boot_info->fb_base        = fb_base;
    boot_info->fb_width       = fb_w;
    boot_info->fb_height      = fb_h;
    boot_info->fb_pitch       = fb_pitch;
    boot_info->fb_pixelformat = fb_pf;
    boot_info->html_base      = html_base;
    boot_info->html_size      = html_size;
    boot_info->reserved       = 0;
    uint32_t *mbi = (uint32_t*)(uintptr_t)mbi_addr;

    // Copy ELF64 PT_LOAD segments to physical load addresses
    Elf64_Phdr *ph = (Elf64_Phdr*)((uint8_t*)kbuf + eh->e_phoff);
    for (uint16_t i=0; i<eh->e_phnum; i++) {
        if (ph[i].p_type == 1 /* PT_LOAD */) {
            void *dst = (void*)(uintptr_t)ph[i].p_paddr;
            void *src = (uint8_t*)kbuf + ph[i].p_offset;
            kmemcpy(dst, src, ph[i].p_filesz);
            if (ph[i].p_memsz > ph[i].p_filesz)
                kmemset((uint8_t*)dst + ph[i].p_filesz, 0, ph[i].p_memsz - ph[i].p_filesz);
        }
    }

    uint64_t entry64 = eh->e_entry;
    // NOTE: After ExitBootServices, ConOut->OutputString is no longer valid
    // (Boot Services console is gone) — calling it here causes #UD. So no puts16 here.

    // Isolated, noinline jump helper: keeps the three operands in fixed registers
    // and prevents inlined puts16 from clobbering rbx between load and jump.
    jump_to_kernel64(entry64, (uint64_t)(uintptr_t)mbi);

    for (;;) __asm__("hlt");
    return EFI_SUCCESS;
}
