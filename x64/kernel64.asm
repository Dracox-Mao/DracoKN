; ============================================================
;  DracoKN x64 - x64/kernel64.asm
;  64 位内核热路径原语 (System V AMD64 ABI)
; ============================================================

bits 64
section .text

; ---- u32 draco_mul32(u32 a in edi, u32 b in esi) -> u32 in eax ----
global draco_mul32
draco_mul32:
    mov eax, edi
    mul esi
    ret

; ---- u32 draco_checksum(const void* p in rdi, u64 n in rsi) -> u32 ----
global draco_checksum
draco_checksum:
    xor eax, eax
.loop:
    test rsi, rsi
    jz .done
    movzx edx, byte [rdi]
    add eax, edx
    inc rdi
    dec rsi
    jmp .loop
.done:
    ret

; ---- void draco_halt(void) ----
global draco_halt
draco_halt:
    cli
.h:
    hlt
    jmp .h
