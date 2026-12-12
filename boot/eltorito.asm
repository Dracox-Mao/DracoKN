; ============================================================
;  DracoKN - boot/eltorito.asm
;  汇编组件: El Torito 光盘引导扇区 (1 个 512 字节扇区)
;    在 16 位实模式运行, 打印一行标识后停机。
;    光盘内的内核镜像 boot/dracokn.bin 由 GRUB 或直接 QEMU 加载,
;    这里提供一个不依赖 GRUB 的最小引导路径。
; ============================================================
bits 16
org 0x7C00
start:
    mov ax, cs
    mov ds, ax
    mov si, msg
.put:
    lodsb
    test al, al
    jz .done
    mov ah, 0x0E
    mov bx, 0x0007
    int 0x10
    jmp .put
.done:
    cli
    hlt
    jmp .done
msg: db 'DracoKN bootloader: use GRUB (multiboot) or QEMU -kernel', 13, 10, 0
times 510-($-$$) db 0
dw 0xAA55
