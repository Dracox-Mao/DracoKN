; ============================================================
;  DracoKN - boot/io.asm
;  汇编组件: 给 Ada 使用的 x86 端口 I/O 例程
;    void draco_outb(uint16 port, uint8 val)
;    uint8 draco_inb(uint16 port)
;  32 位 cdecl 调用约定
; ============================================================

bits 32
section .text

; ---- draco_outb(port, val) : [esp+4]=port, [esp+8]=val ----
global draco_outb
draco_outb:
    mov dx, [esp + 4]
    mov al, [esp + 8]
    out dx, al
    ret

; ---- draco_inb(port) -> al : [esp+4]=port ----
global draco_inb
draco_inb:
    mov dx, [esp + 4]
    in al, dx
    movzx eax, al
    ret

; ---- draco_io_wait : 往 0x80 端口写 0, 经典 IO 延迟 ----
global draco_io_wait
draco_io_wait:
    out 0x80, al
    ret
