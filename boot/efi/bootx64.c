// ============================================================
//  DracoKN - boot/efi/bootx64.c
//  UEFI x86_64 Bootloader -> loads \boot\dracokn.bin (ELF32)
//  Exits BootServices, drops from Long Mode -> 32-bit Protected Mode,
//  and jumps to Multiboot _start with eax=0x2BADB002.
// ============================================================

#include <stdint.h>
#include <stddef.h>

/* ---- 由 boot/efi/desktop.c 提供 ---- */
char *efi_utf16_to_ascii(const void *fp);
void  launch_desktop(void *st, void *bs, void *image_handle, const char *html_path);

typedef uint16_t CHAR16;
typedef uint64_t UINTN;
typedef uint64_t EFI_STATUS;
typedef void*    EFI_HANDLE;

#define EFIAPI __attribute__((ms_abi))
#define EFI_SUCCESS 0

typedef struct {
    uint32_t Data1;
    uint16_t Data2;
    uint16_t Data3;
    uint8_t  Data4[8];
} EFI_GUID;

typedef struct {
    uint64_t Signature;
    uint32_t Revision;
    uint32_t HeaderSize;
    uint32_t CRC32;
    uint32_t Reserved;
} EFI_TABLE_HEADER;

typedef struct {
    EFI_STATUS (EFIAPI *Reset)(void *This, uint8_t ExtendedVerification);
    EFI_STATUS (EFIAPI *OutputString)(void *This, const CHAR16 *String);
} SIMPLE_TEXT_OUTPUT_PROTOCOL;

typedef struct {
    uint32_t Type;
    uint64_t PhysicalStart;
    uint64_t VirtualStart;
    uint64_t NumberOfPages;
    uint64_t Attribute;
} EFI_MEMORY_DESCRIPTOR;

typedef struct {
    EFI_TABLE_HEADER Hdr;
    void *RaiseTPL;
    void *RestoreTPL;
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
    void *LoadImage; void *StartImage; void *Exit; void *UnloadImage;
    EFI_STATUS (EFIAPI *ExitBootServices)(EFI_HANDLE ImageHandle, UINTN MapKey);
} EFI_BOOT_SERVICES;

typedef struct {
    EFI_TABLE_HEADER Hdr;
    CHAR16 *FirmwareVendor;
    uint32_t FirmwareRevision;
    EFI_HANDLE ConsoleInHandle;
    void *ConIn;
    EFI_HANDLE ConsoleOutHandle;
    SIMPLE_TEXT_OUTPUT_PROTOCOL *ConOut;
    EFI_HANDLE StandardErrorHandle;
    SIMPLE_TEXT_OUTPUT_PROTOCOL *StdErr;
    void *RuntimeServices;
    EFI_BOOT_SERVICES *BootServices;
} EFI_SYSTEM_TABLE;

typedef struct {
    uint32_t Revision;
    EFI_HANDLE ParentHandle;
    EFI_SYSTEM_TABLE *SystemTable;
    EFI_HANDLE DeviceHandle;
} EFI_LOADED_IMAGE_PROTOCOL;

typedef struct EFI_FILE_PROTOCOL {
    uint64_t Revision;
    EFI_STATUS (EFIAPI *Open)(struct EFI_FILE_PROTOCOL *This, struct EFI_FILE_PROTOCOL **NewHandle, const CHAR16 *FileName, uint64_t OpenMode, uint64_t Attributes);
    EFI_STATUS (EFIAPI *Close)(struct EFI_FILE_PROTOCOL *This);
    void *Delete;
    EFI_STATUS (EFIAPI *Read)(struct EFI_FILE_PROTOCOL *This, UINTN *BufferSize, void *Buffer);
    void *Write;
    void *GetPosition;
    void *SetPosition;
    EFI_STATUS (EFIAPI *GetInfo)(struct EFI_FILE_PROTOCOL *This, EFI_GUID *InformationType, UINTN *BufferSize, void *Buffer);
} EFI_FILE_PROTOCOL;

typedef struct {
    uint64_t Revision;
    EFI_STATUS (EFIAPI *OpenVolume)(void *This, EFI_FILE_PROTOCOL **Root);
} EFI_SIMPLE_FILE_SYSTEM_PROTOCOL;

static EFI_GUID LOADED_IMAGE_GUID = {0x5B1B31A1, 0x9562, 0x11d2, {0x8E,0x3F,0x00,0xA0,0xC9,0x69,0x72,0x3B}};
static EFI_GUID SIMPLE_FS_GUID    = {0x964e5b22, 0x6459, 0x11d2, {0x8e,0x39,0x00,0xa0,0xc9,0x69,0x72,0x3b}};
static EFI_GUID FILE_INFO_GUID    = {0x09576e92, 0x6d3f, 0x11d2, {0x8e,0x39,0x00,0xa0,0xc9,0x69,0x72,0x3b}};

// ELF32 structures
typedef struct {
    uint8_t  e_ident[16];
    uint16_t e_type;
    uint16_t e_machine;
    uint32_t e_version;
    uint32_t e_entry;
    uint32_t e_phoff;
    uint32_t e_shoff;
    uint32_t e_flags;
    uint16_t e_ehsize;
    uint16_t e_phentsize;
    uint16_t e_phnum;
} __attribute__((packed)) Elf32_Ehdr;

typedef struct {
    uint32_t p_type;
    uint32_t p_offset;
    uint32_t p_vaddr;
    uint32_t p_paddr;
    uint32_t p_filesz;
    uint32_t p_memsz;
    uint32_t p_flags;
    uint32_t p_align;
} __attribute__((packed)) Elf32_Phdr;

typedef struct {
    uint32_t flags;
    uint32_t mem_lower;
    uint32_t mem_upper;
} __attribute__((packed)) MultibootInfo;

static void puts16(EFI_SYSTEM_TABLE *st, const CHAR16 *s) {
    st->ConOut->OutputString(st->ConOut, s);
}

static void kmemcpy(void *dst, const void *src, UINTN n) {
    uint8_t *d = (uint8_t *)dst;
    const uint8_t *s = (const uint8_t *)src;
    for (UINTN i = 0; i < n; i++) d[i] = s[i];
}

static void kmemset(void *dst, uint8_t v, UINTN n) {
    uint8_t *d = (uint8_t *)dst;
    for (UINTN i = 0; i < n; i++) d[i] = v;
}

// 32-bit protected mode trampoline stub (assembled as raw machine code in low mem)
// Entry in 32-bit compatibility mode:
//   edi = entry32, esi = mbi_ptr
//   1. disable CR0.PG
//   2. clear EFER.LME (MSR 0xC0000080)
//   3. clear CR4.PAE
//   4. set ds=es=fs=gs=ss=0x10
//   5. eax=0x2BADB002, ebx=esi, jmp edi
static const uint8_t tramp32_code[] = {
    // mov eax, cr0; btr eax, 31; mov cr0, eax
    0x0F, 0x20, 0xC0,
    0x0F, 0xBA, 0xF0, 0x1F,
    0x0F, 0x22, 0xC0,
    // mov ecx, 0xC0000080; rdmsr; btr eax, 8; wrmsr
    0xB9, 0x80, 0x00, 0x00, 0xC0,
    0x0F, 0x32,
    0x0F, 0xBA, 0xF0, 0x08,
    0x0F, 0x30,
    // mov eax, cr4; btr eax, 5; mov cr4, eax
    0x0F, 0x20, 0xE0,
    0x0F, 0xBA, 0xF0, 0x05,
    0x0F, 0x22, 0xE0,
    // mov ax, 0x10; mov ds,ax; mov es,ax; mov fs,ax; mov gs,ax; mov ss,ax
    0x66, 0xB8, 0x10, 0x00,
    0x8E, 0xD8, 0x8E, 0xC0, 0x8E, 0xE0, 0x8E, 0xE8, 0x8E, 0xD0,
    // mov eax, 0x2BADB002; mov ebx, esi; jmp edi
    0xB8, 0x02, 0xB0, 0xAD, 0x2B,
    0x89, 0xF3,
    0xFF, 0xE7
};

typedef struct {
    uint64_t null_desc;
    uint64_t code32_desc;
    uint64_t data32_desc;
} __attribute__((packed)) GdtTable;

typedef struct {
    uint16_t limit;
    uint64_t base;
} __attribute__((packed)) Gdtr;

EFI_STATUS EFIAPI efi_main(EFI_HANDLE ImageHandle, EFI_SYSTEM_TABLE *SystemTable) {    EFI_BOOT_SERVICES *bs = SystemTable->BootServices;
    puts16(SystemTable, L"DracoKN UEFI Bootloader (x86_64 -> i386 Multiboot)\r\n");

    EFI_LOADED_IMAGE_PROTOCOL *loaded = NULL;
    if (bs->HandleProtocol(ImageHandle, &LOADED_IMAGE_GUID, (void **)&loaded) != EFI_SUCCESS) {
        puts16(SystemTable, L"ERR: LoadedImageProtocol\r\n");
        for (;;) __asm__("hlt");
    }

    EFI_SIMPLE_FILE_SYSTEM_PROTOCOL *fs = NULL;
    if (bs->HandleProtocol(loaded->DeviceHandle, &SIMPLE_FS_GUID, (void **)&fs) != EFI_SUCCESS) {
        puts16(SystemTable, L"ERR: SimpleFileSystem\r\n");
        for (;;) __asm__("hlt");
    }

    EFI_FILE_PROTOCOL *root = NULL;
    if (fs->OpenVolume(fs, &root) != EFI_SUCCESS) {
        puts16(SystemTable, L"ERR: OpenVolume\r\n");
        for (;;) __asm__("hlt");
    }

    // ---- AAROS 桌面：可选。默认走 WebKit kiosk 图形桌面，CLI 仍随时可用 ----
    {
        EFI_FILE_PROTOCOL *hfile = NULL;
        int desktop_enabled = 1;   // 可在 UEFI Shell: set aaros.cli 1 -> 强制 CLI
        if (root->Open(root, &hfile, L"\\boot\\aaros.html", 1 /* READ */, 0) == EFI_SUCCESS) {
            char *path = efi_utf16_to_ascii(hfile);
            hfile->Close(hfile);
            if (desktop_enabled) {
                puts16(SystemTable, L"AAROS desktop found -> launching WebKit kiosk UI\r\n");
                launch_desktop(SystemTable, bs, ImageHandle, path);
                // kiosk 退出或不存在时，继续以传统 CLI 方式引导内核
            }
        }
    }

    EFI_FILE_PROTOCOL *kfile = NULL;
    if (root->Open(root, &kfile, L"\\boot\\dracokn.bin", 1 /* READ */, 0) != EFI_SUCCESS) {
        puts16(SystemTable, L"ERR: cannot open \\boot\\dracokn.bin\r\n");
        for (;;) __asm__("hlt");
    }

    uint8_t info_buf[256];
    UINTN info_sz = sizeof(info_buf);
    if (kfile->GetInfo(kfile, &FILE_INFO_GUID, &info_sz, info_buf) != EFI_SUCCESS) {
        puts16(SystemTable, L"ERR: GetInfo\r\n");
        for (;;) __asm__("hlt");
    }
    uint64_t file_size = *(uint64_t *)(info_buf + 8);

    void *kbuf = NULL;
    if (bs->AllocatePool(2 /* EfiLoaderData */, (UINTN)file_size, &kbuf) != EFI_SUCCESS) {
        puts16(SystemTable, L"ERR: AllocatePool\r\n");
        for (;;) __asm__("hlt");
    }

    UINTN read_sz = (UINTN)file_size;
    if (kfile->Read(kfile, &read_sz, kbuf) != EFI_SUCCESS) {
        puts16(SystemTable, L"ERR: Read kernel\r\n");
        for (;;) __asm__("hlt");
    }
    kfile->Close(kfile);
    root->Close(root);

    Elf32_Ehdr *eh = (Elf32_Ehdr *)kbuf;
    if (eh->e_ident[0] != 0x7F || eh->e_ident[1] != 'E' || eh->e_ident[2] != 'L' || eh->e_ident[3] != 'F') {
        puts16(SystemTable, L"ERR: invalid ELF32 header\r\n");
        for (;;) __asm__("hlt");
    }

    puts16(SystemTable, L"Kernel loaded. Exiting BootServices & switching to i386...\r\n");

    // Prepare low-memory (< 1 MiB) area at 0x8000 for GDT, trampoline, and MBI
    uint64_t low_addr = 0x8000;
    bs->AllocatePages(2 /* AllocateAddress */, 2 /* EfiLoaderData */, 1, &low_addr);

    // Pre-allocate kernel physical memory at 0x00100000 (2 MiB = 512 pages) before ExitBootServices
    uint64_t kern_addr = 0x00100000;
    bs->AllocatePages(2 /* AllocateAddress */, 2 /* EfiLoaderData */, 512, &kern_addr);

    uint8_t *low = (uint8_t *)0x8000;
    kmemset(low, 0, 4096);
    GdtTable *gdt = (GdtTable *)(low + 0x00);
    gdt->null_desc   = 0x0000000000000000ULL;
    gdt->code32_desc = 0x00CF9A000000FFFFULL; // 32-bit code: base=0, limit=4G, D=1, L=0
    gdt->data32_desc = 0x00CF92000000FFFFULL; // 32-bit data: base=0, limit=4G, B=1

    Gdtr *gdtr = (Gdtr *)(low + 0x40);
    gdtr->limit = sizeof(GdtTable) - 1;
    gdtr->base  = (uint64_t)(uintptr_t)gdt;

    uint8_t *tramp = low + 0x100;
    kmemcpy(tramp, tramp32_code, sizeof(tramp32_code));

    MultibootInfo *mbi = (MultibootInfo *)(low + 0x200);
    mbi->flags = 0;

    // GetMemoryMap & ExitBootServices
    UINTN mmap_sz = 0, map_key = 0, desc_sz = 0;
    uint32_t desc_ver = 0;
    uint8_t mmap_buf[16384];
    for (int tries = 0; tries < 5; tries++) {
        mmap_sz = sizeof(mmap_buf);
        if (bs->GetMemoryMap(&mmap_sz, mmap_buf, &map_key, &desc_sz, &desc_ver) == EFI_SUCCESS) {
            if (bs->ExitBootServices(ImageHandle, map_key) == EFI_SUCCESS) {
                break;
            }
        }
    }

    __asm__ volatile("cli");

    // Copy ELF32 PT_LOAD segments to their physical load addresses (0x00100000+)
    Elf32_Phdr *ph = (Elf32_Phdr *)((uint8_t *)kbuf + eh->e_phoff);
    for (uint16_t i = 0; i < eh->e_phnum; i++) {
        if (ph[i].p_type == 1 /* PT_LOAD */) {
            void *dst = (void *)(uintptr_t)ph[i].p_paddr;
            void *src = (uint8_t *)kbuf + ph[i].p_offset;
            kmemcpy(dst, src, ph[i].p_filesz);
            if (ph[i].p_memsz > ph[i].p_filesz) {
                kmemset((uint8_t *)dst + ph[i].p_filesz, 0, ph[i].p_memsz - ph[i].p_filesz);
            }
        }
    }

    uint32_t entry32 = eh->e_entry;
    uint32_t mbi32   = (uint32_t)(uintptr_t)mbi;

    // Load 32-bit GDT and far-return into 32-bit compatibility mode trampoline
    // Note: lretq in 64-bit mode pops 64-bit RIP then 64-bit CS (push CS first, then RIP!)
    __asm__ volatile(
        "lgdt (%0)\n"
        "movl %k1, %%edi\n"
        "movl %k2, %%esi\n"
        "pushq $0x08\n"
        "pushq %3\n"
        "lretq\n"
        :
        : "r"(gdtr), "r"((uint64_t)entry32), "r"((uint64_t)mbi32), "r"((uint64_t)(uintptr_t)tramp)
        : "rdi", "rsi", "memory"
    );

    for (;;) __asm__("hlt");
    return EFI_SUCCESS;
}
