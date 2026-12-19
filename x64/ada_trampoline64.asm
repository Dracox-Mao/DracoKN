; ============================================================
;  DracoKN x64 - x64/ada_trampoline64.asm
;  64 位 Ada 调用外壳 (System V AMD64 ABI)
;  draco_ada_boot 尾调用 dracokn_boot_ada。
;  注意: 原生 x86-64 GNAT 无 VRF / 无 vstack / %edi 不是基址寄存器，
;        直接使用真实栈，薄壳即可。
; ============================================================

bits 64
section .text

extern dracokn_boot_ada

global draco_ada_boot
draco_ada_boot:
    ; 保持 16 字节栈对齐: 入口 rsp%16==8 (EFI 用 call 跳来)，
    ; 这里先对齐再调用。若 EFI 用 jmp 跳来则 rsp%16==0，直接调用。
    sub rsp, 8
    call dracokn_boot_ada
    add rsp, 8
    ret
