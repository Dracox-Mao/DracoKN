; ============================================================
;  DracoKN - boot/eltorito.asm
;  El Torito 光盘引导扇区 (1 个 512 字节扇区)
;
;  布局约束（重要）:
;    offset 0x00..0x02  jmp short real_start
;    offset 0x03..0x07  NOP 填充
;    offset 0x08..0x3F  **BIOS Parameter Block / Boot Info Table 保留区**
;                       xorriso -boot-info-table 会覆写 0x08..0x3F 共 56 字节，
;                       这里必须是零填充，不得放置任何可执行代码！
;
;  功能: 打印 AAROS 横幅 + 引导提示后停机（告知性引导器）。
;        真正引导内核走 UEFI (BOOTX64.EFI) 或 qemu -kernel。
; ============================================================
bits 16
org 0x7C00

start:
    jmp short real_start
    nop
    nop
    nop
    nop
    nop
    ; ---- offset 0x08 : boot-info-table 保留区 ----
    ; xorriso 实际覆写 0x08..0x3F（含 0x3F，共 56 字节），
    ; 所以代码必须从 0x40 之后开始，这里留到 0x48 更保险。
    times 71 db 0
    ; ---- offset 0x48 ----

real_start:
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
hint:   db 'BIOS boot sector is informational only.', 13, 10
        db 'Boot with UEFI (EFI/BOOT/BOOTX64.EFI) or', 13, 10
        db 'qemu-system-x86_64 -kernel dist/dracokn.bin', 13, 10, 0

times 510-($-$$) db 0
dw 0xAA55
