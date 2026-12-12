; ============================================================
;  DracoKN - boot/boot.asm
;  汇编组件: Multiboot 头 + 32 位启动入口 + 内核栈
;    GRUB 与 qemu -kernel 都能识别
;    rust: dracokn_init(magic, mbi)   Ada: dracokn_boot()
; ============================================================

bits 32

MB_MAGIC    equ 0x1BADB002
MB_ALIGN    equ 1 << 0
MB_MEMINFO  equ 1 << 1
MB_FLAGS    equ MB_ALIGN | MB_MEMINFO
MB_CHECKSUM equ -(MB_MAGIC + MB_FLAGS)

; ---------- Multiboot 头 (链接脚本置于 0x100000) ----------
section .multiboot
align 4
    dd MB_MAGIC
    dd MB_FLAGS
    dd MB_CHECKSUM

; ---------- 入口 ----------
section .text
global _start
extern dracokn_init
extern draco_ada_boot

_start:
    cli
    mov esp, stack_top
    cld
    ; 保留 Multiboot 的 eax(magic) / ebx(mbi) 再清寄存器
    mov esi, eax
    mov edi, ebx
    xor eax, eax
    xor ebx, ebx
    xor ecx, ecx
    xor edx, edx

    ; Rust: dracokn_init(multiboot_magic, multiboot_info)
    push edi
    push esi
    call dracokn_init
    add  esp, 8

    ; Ada: dracokn_boot()
    call draco_ada_boot

.halt:
    cli
    hlt
    jmp .halt

; ---------- 16 KiB 内核栈 ----------
section .bss
align 16
stack_bottom:
    resb 16384
stack_top:
