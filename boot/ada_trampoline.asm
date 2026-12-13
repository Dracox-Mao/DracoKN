; ============================================================
;  DracoKN - boot/ada_trampoline.asm
;  汇编组件: Ada 统一调用外壳 —— 原生 i386 版 (P0 1.3, 2026-12-13)
;
;  变更说明: Ada 改由原生 gcc -m32 直接编译后, 直译代码不再把
;  x0..x30 视作虚拟寄存器, i386 ABI 直接使用真实栈。因此:
;    * 删除 VRF (0x200 字节 %edi 基址寄存器文件模拟)
;    * 删除 64 KiB .bss vstack 虚拟栈
;    * %edi 不再被占用 (cdecl 下它只是普通可溢出寄存器)
;  draco_ada_boot 退化为薄壳, boot.asm 调用点保持不变。
;
;  栈保护桩 (__stack_chk_guard / __stack_chk_fail) 仍保留:
;  build.sh 原生分支虽以 -fno-stack-protector 编译, 但保留钩子
;  可让任何残留检查路径安全记录 'S' 后继续, 而非停机。
; ============================================================

bits 32
section .text

extern dracokn_boot_ada

global draco_ada_boot
draco_ada_boot:
    push ebp
    mov ebp, esp
    call dracokn_boot_ada
    leave
    ret

; ---- GNAT 默认插入的栈保护钩子 ----
global __stack_chk_fail
__stack_chk_fail:
    ; 深拷贝诊断: 打印 'S' 后继续 (而不是停机)
    push eax
    push edx
    mov al, 'S'
    out 0xE9, al
    mov dx, 0x3F8
    out dx, al
    pop edx
    pop eax
    ret

section .data
align 4
global __stack_chk_guard
__stack_chk_guard:
    dd 0
