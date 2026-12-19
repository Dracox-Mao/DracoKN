; ============================================================
;  DracoKN x64 - x64/libc64.asm
;  64 位裸机基础服务 (System V AMD64 ABI)
;    * 端口 I/O、16550 UART 串口
;    * mem* 族
;    * Ada / Rust 运行时垫片
;  参数寄存器: rdi, rsi, rdx, rcx, r8, r9；返回: rax
; ============================================================

bits 64
section .text

; ---------- draco_outb(port: u16 in di, val: u8 in sil) ----------
global draco_outb
draco_outb:
    mov dx, di
    mov al, sil
    out dx, al
    ret

; ---------- draco_inb(port: u16 in di) -> u8 in al ----------
global draco_inb
draco_inb:
    mov dx, di
    in al, dx
    ret

; ---------- draco_serial_init() ----------
global draco_serial_init
draco_serial_init:
    mov dx, 0x3F9
    xor al, al
    out dx, al
    mov dx, 0x3FB
    mov al, 0x80
    out dx, al
    mov dx, 0x3F8
    mov al, 3
    out dx, al
    mov dx, 0x3F9
    xor al, al
    out dx, al
    mov dx, 0x3FB
    mov al, 3
    out dx, al
    mov dx, 0x3FA
    mov al, 0xC7
    out dx, al
    mov dx, 0x3FC
    mov al, 0x0B
    out dx, al
    ret

; ---------- draco_uart_putc(c: u8 in dil) ----------
global draco_uart_putc
draco_uart_putc:
    push rbx
    mov bl, dil
    mov rcx, 0x100000
.wait:
    mov dx, 0x3FD
    in al, dx
    test al, 0x20
    jnz .ready
    dec rcx
    jnz .wait
.ready:
    mov al, bl
    mov dx, 0x3F8
    out dx, al
    out 0xE9, al
    pop rbx
    ret

; ---------- draco_uart_puts(p: ptr in rdi, n: u64 in rsi) ----------
global draco_uart_puts
draco_uart_puts:
    push rbx
    push r12
    push r13
    mov r12, rdi
    mov r13, rsi
.l:
    test r13, r13
    jz .d
    mov bl, byte [r12]
    mov rcx, 0x100000
.w2:
    mov dx, 0x3FD
    in al, dx
    test al, 0x20
    jnz .r2
    dec rcx
    jnz .w2
.r2:
    mov al, bl
    mov dx, 0x3F8
    out dx, al
    out 0xE9, al
    inc r12
    dec r13
    jmp .l
.d:
    pop r13
    pop r12
    pop rbx
    ret

; ---------- 内存例程 (System V: rdi=dst, rsi=src, rdx=n) ----------
global memset
memset:
    mov rax, rdi
    mov rcx, rdx
    mov edx, esi
    rep stosb
    ret

global memcpy
memcpy:
    mov rax, rdi
    mov rcx, rdx
    rep movsb
    ret

global memmove
memmove:
    mov rax, rdi
    mov rcx, rdx
    cmp rdi, rsi
    jbe .fwd
    std
    lea rsi, [rsi + rcx - 1]
    lea rdi, [rdi + rcx - 1]
    rep movsb
    cld
    ret
.fwd:
    rep movsb
    ret

global memcmp
memcmp:
    xor rax, rax
.l:
    test rdx, rdx
    jz .eq
    mov al, byte [rdi]
    mov dl, byte [rsi]
    cmp al, dl
    jne .ne
    inc rdi
    inc rsi
    dec rdx
    jmp .l
.eq:
    xor eax, eax
    ret
.ne:
    movzx eax, al
    movzx edx, dl
    sub eax, edx
    ret

global bcmp
bcmp:
    jmp memcmp

; ---------- Ada 运行时垫片 ----------
global adainit
global ada_final
global __gnat_initialize
global __gnat_last_chance_handler
global __gnat_rcheck_CE_Index_Check
global __gnat_rcheck_CE_Range_Check
global __gnat_rcheck_CE_Overflow_Check
global __gnat_rcheck_CE_Divide_By_Zero
global __gnat_raise_nodefer_with_msg
global __gnat_raise_exception
global raise

adainit:
ada_final:
__gnat_initialize:
    ret

__gnat_last_chance_handler:
__gnat_rcheck_CE_Index_Check:
__gnat_rcheck_CE_Range_Check:
__gnat_rcheck_CE_Overflow_Check:
__gnat_rcheck_CE_Divide_By_Zero:
__gnat_raise_nodefer_with_msg:
__gnat_raise_exception:
raise:
    cli
.z:
    hlt
    jmp .z

; ---------- Rust 运行时垫片 ----------
global rust_eh_personality
rust_eh_personality:
    ret

global __rust_alloc
global __rust_dealloc
global __rust_realloc
global __rust_alloc_zeroed
__rust_alloc:
__rust_dealloc:
__rust_realloc:
__rust_alloc_zeroed:
    xor eax, eax
    ret
