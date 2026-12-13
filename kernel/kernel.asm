; ============================================================
;  DracoKN - kernel/kernel.asm
;  汇编组件: 内核热路径原语 (被 Ada 与 Rust 直接调用)
; ============================================================

bits 32
section .text

; ---- uint32 draco_mul32(uint32 a, uint32 b) ----
global draco_mul32
draco_mul32:
    push ebp
    mov ebp, esp
    push edx
    mov eax, [ebp + 8]
    mul dword [ebp + 12]
    pop edx
    pop ebp
    ret

; ---- uint32 draco_checksum(const void* p, uint32 n) : 字节和 ----
global draco_checksum
draco_checksum:
    push ebp
    mov ebp, esp
    push esi
    push ecx
    mov esi, [ebp + 8]
    mov ecx, [ebp + 12]
    xor eax, eax
.loop:
    test ecx, ecx
    jz .done
    movzx edx, byte [esi]
    add eax, edx
    inc esi
    dec ecx
    jmp .loop
.done:
    pop ecx
    pop esi
    pop ebp
    ret

; ---- void draco_halt(void) ----
global draco_halt
draco_halt:
    cli
.h:
    hlt
    jmp .h
