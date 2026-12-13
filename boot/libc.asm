; ============================================================
;  DracoKN - boot/libc.asm
;  汇编组件: 裸机基础服务
;    * x86 端口 I/O 原语
;    * 16550 UART 串口初始化与输出
;    * mem* 族、Ada/Rust 运行时垫片
;  Ada 与 Rust 两个语言层都依赖这里的汇编实现
; ============================================================

bits 32
section .text

; ---------- x86 端口 I/O ----------
global draco_outb
draco_outb:
    push ebp
    mov ebp, esp
    mov edx, [ebp + 8]
    mov eax, [ebp + 12]
    out dx, al
    pop ebp
    ret

global draco_inb
draco_inb:
    push ebp
    mov ebp, esp
    push edx
    mov edx, [ebp + 8]
    in al, dx
    movzx eax, al
    pop edx
    pop ebp
    ret

; ---------- COM1 初始化 ----------
global draco_serial_init
draco_serial_init:
    push ebp
    mov ebp, esp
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
    pop ebp
    ret

; ---- void draco_uart_putc(char c) ----
global draco_uart_putc
draco_uart_putc:
    push ebp
    mov ebp, esp
    push edx
    push ebx
    mov bl, [ebp + 8]
    mov ecx, 0x100000
.wait:
    mov dx, 0x3FD
    in al, dx
    test al, 0x20
    jnz .ready
    dec ecx
    jnz .wait
.ready:
    mov al, bl
    mov dx, 0x3F8
    out dx, al
    mov al, bl
    out 0xE9, al
    pop ebx
    pop edx
    pop ebp
    ret

; ---- void draco_uart_puts(const char* p, uint32 n) ----
global draco_uart_puts
draco_uart_puts:
    push ebp
    mov ebp, esp
    push esi
    push ecx
    push ebx
    push edx
    mov esi, [ebp + 8]
    mov ecx, [ebp + 12]
.l:
    test ecx, ecx
    jz .d
    mov bl, [esi]
    push ecx
    mov ecx, 0x100000
.w2:
    mov dx, 0x3FD
    in al, dx
    test al, 0x20
    jnz .r2
    dec ecx
    jnz .w2
.r2:
    mov al, bl
    mov dx, 0x3F8
    out dx, al
    mov al, bl
    out 0xE9, al
    pop ecx
    inc esi
    dec ecx
    jmp .l
.d:
    pop edx
    pop ebx
    pop ecx
    pop esi
    pop ebp
    ret

; ---------- 内存例程 ----------
global memset
memset:
    push ebp
    mov ebp, esp
    push edi
    mov edi, [ebp + 8]
    mov eax, [ebp + 12]
    mov ecx, [ebp + 16]
    rep stosb
    mov eax, [ebp + 8]
    pop edi
    pop ebp
    ret

global memcpy
memcpy:
    push ebp
    mov ebp, esp
    push esi
    push edi
    mov edi, [ebp + 8]
    mov esi, [ebp + 12]
    mov ecx, [ebp + 16]
    rep movsb
    mov eax, [ebp + 8]
    pop edi
    pop esi
    pop ebp
    ret

global memmove
memmove:
    push ebp
    mov ebp, esp
    push esi
    push edi
    mov edi, [ebp + 8]
    mov esi, [ebp + 12]
    mov ecx, [ebp + 16]
    mov eax, edi
    cmp edi, esi
    jbe .fwd
    std
    lea esi, [esi + ecx - 1]
    lea edi, [edi + ecx - 1]
    rep movsb
    cld
    jmp .done
.fwd:
    rep movsb
.done:
    pop edi
    pop esi
    pop ebp
    ret

global memcmp
memcmp:
    push ebp
    mov ebp, esp
    push esi
    push edi
    mov esi, [ebp + 8]
    mov edi, [ebp + 12]
    mov ecx, [ebp + 16]
.l:
    test ecx, ecx
    jz .eq
    mov al, [esi]
    mov dl, [edi]
    cmp al, dl
    jne .ne
    inc esi
    inc edi
    dec ecx
    jmp .l
.eq:
    xor eax, eax
    jmp .out
.ne:
    movzx eax, al
    movzx edx, dl
    sub eax, edx
.out:
    pop edi
    pop esi
    pop ebp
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
