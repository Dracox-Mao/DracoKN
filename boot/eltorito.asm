; ============================================================
;  DracoKN - boot/eltorito.asm
;  El Torito 光盘引导扇区 (1 个 512 字节扇区)
;
;  说明: 本扇区是一个「告知性」引导器 —— 在 16 位实模式下打印
;        AAROS 启动横幅，并提示使用 UEFI (BOOTX64.EFI) 或
;        QEMU -kernel 启动 DracoKN 内核，随后停机。
;
;        真正能引导内核的路径是 UEFI: boot/efi/bootx64.c
;        (BIOS 侧的完整 32 位加载器尚未实现，勿在此处沿用半成品)
; ============================================================
bits 16
org 0x7C00

start:
    cli
    xor ax, ax
    mov ds, ax
    mov es, ax
    mov ss, ax
    mov sp, 0x7C00
    sti

    mov si, banner
.put:
    lodsb
    test al, al
    jz .done
    mov ah, 0x0E
    mov bx, 0x0007
    int 0x10
    jmp .put

.done:
    mov si, hint
.put2:
    lodsb
    test al, al
    jz .halt
    mov ah, 0x0E
    mov bx, 0x0007
    int 0x10
    jmp .put2

.halt:
    cli
    hlt
    jmp .halt

banner: db 'AAROS / DracoKN', 13, 10
        db 'Ada x Assembly x Rust', 13, 10, 13, 10, 0
hint:   db 'This BIOS boot sector is informational only.', 13, 10
        db 'Boot with UEFI (EFI/BOOT/BOOTX64.EFI) or', 13, 10
        db '`qemu-system-x86_64 -kernel boot/dracokn.bin`.', 13, 10, 0

times 510-($-$$) db 0
dw 0xAA55
