; ============================================================
;  DracoKN - boot/ada_trampoline.asm
;  汇编组件: Ada(直译) 统一调用外壳
;    x86ify 直译的 Ada 过程把 x0..x30 视作虚拟寄存器,
;    %edi = 虚拟寄存器文件 (VRF) 基址。本外壳把 VRF 放在
;    真实栈顶之上 (而不是 .bss), 这样 Ada 用到的 "sp"/x7
;    也能正常指向一块可增长的内存。
;
;  VRF 布局 (以 %edi 为基):
;    +0       保存 EBP
;    +8       V30  (= x30, 链接寄存器)
;    +16..    V0..V29 (每个 8 字节)
;    +256     V31  (= xzr 零槽)
;    +264     V32  (= sp 帧基址)
; ============================================================

bits 32
section .text

extern dracokn_boot_ada

global draco_ada_boot
draco_ada_boot:
    push ebp
    mov ebp, esp
    ; 留出 VRF 空间 (0x200 字节) 并清零
    sub esp, 0x200
    mov edi, esp
    push ecx
    push eax
    xor eax, eax
    mov ecx, 0x80
.z:
    mov [edi + ecx*4 - 4], eax
    dec ecx
    jnz .z
    pop eax
    pop ecx
    ; 保存 EBP, 设好 V30(链接寄存器)
    mov [edi], ebp
    mov eax, [ebp + 4]
    mov [edi + 8], eax
    ; V32 = 虚拟栈顶 (与 VRF 不重叠, 定位在 BSS 的 vstack 区)
    mov ecx, vstack_top
    mov [edi + 0x108], ecx
    call dracokn_boot_ada
    leave
    ret

; ---- void *draco_ada_vrf(void) ----
global draco_ada_vrf
draco_ada_vrf:
    mov eax, edi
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

; 虚拟栈: Ada 直译代码用它做过程栈
section .bss
align 16
vstack_bottom:
    resb 65536
vstack_top:

section .data
align 4
global __stack_chk_guard
__stack_chk_guard:
    dd 0
