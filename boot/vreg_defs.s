; ============================================================
;  DracoKN - boot/vreg_defs.s
;  汇编组件: Ada(经 x86ify 直译) 使用的虚拟寄存器堆
;    V0..V31  ->  draco_vreg_area 里的 32 个 8 字节槽
;    ebp 作为虚拟寄存器基址, 输出例程自己保存/恢复
; ============================================================

bits 32

;  V<n>(%ebp) 展开:  n*8(%ebp)
%define V(n) (n)*8

section .bss
align 16
global draco_vreg_area
draco_vreg_area:
    resb 32*8 + 64
