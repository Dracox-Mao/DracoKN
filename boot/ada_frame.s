; ============================================================
;  DracoKN - boot/ada_frame.s
;  汇编组件: Ada 直译代码的「虚拟寄存器文件」桩
;    x86ify.py 生成的代码期望:
;      %edi = VREG_BASE (虚拟寄存器文件基址)
;      VREG_OFF = 0, VR0..VR31 每槽 8 字节
;    每个 Ada 函数入口:
;      push %ebp ; mov %esp,%ebp ; push %edi
;      lea draco_vreg_area, %edi   <-- 由本文件宏实现
;      ...函数体...
;      pop %edi ; leave ; ret
;   为了不改动直译代码, 这里把 draco_vreg_setup / draco_vreg_restore
;   编成可 call/ret 的叶子例程, 由 boot.asm 在进入 Ada 之前铺好基址,
;   并在 Ada 的每个顶层过程里就地调用。
; ============================================================

bits 32
section .text

; void draco_vreg_setup()  : edi = &draco_vreg_area
global draco_vreg_setup
draco_vreg_setup:
    mov edi, draco_vreg_area
    xor eax, eax
    xor ecx, ecx
.z:
    mov dword [edi + ecx*8], 0
    mov dword [edi + ecx*8 + 4], 0
    inc ecx
    cmp ecx, 33
    jb .z
    ret

; void draco_vreg_restore() : 保留为对称口
global draco_vreg_restore
draco_vreg_restore:
    ret

section .bss
align 16
global draco_vreg_area
draco_vreg_area:
    resb 33*8 + 64
