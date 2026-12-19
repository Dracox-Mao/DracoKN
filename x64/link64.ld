/* ============================================================
 *  DracoKN x86-64 — 链接脚本 (Long Mode)
 *  加载基址 0x100000，与 32 位版保持一致，便于 EFI 加载器复用。
 *  EFI bootloader 直接读取 ELF64 program headers 加载 PT_LOAD。
 * ============================================================ */
ENTRY(_start64)

SECTIONS
{
    . = 0x00100000;

    .text      : { *(.text*) }
    .rodata    : { *(.rodata*) }
    .data      : { *(.data*) }

    . = ALIGN(16);
    .bss : {
        __bss_start = .;
        *(.bss*)
        *(COMMON)
        __bss_end = .;
    }

    . = ALIGN(4096);
    __kernel_end = .;

    /DISCARD/ : { *(.eh_frame) *(.comment) *(.note*) *(.gnu*) }
}
