; ============================================================
;  DracoKN x64 - x64/boot64.asm
;  64 位内核入口 (Long Mode, System V AMD64 ABI)
;    由 EFI bootloader 直接跳转进入（固件已建立 Long Mode + 页表 + GDT）
;    rdi = boot magic (0xAA64AA64)
;    rsi = boot info 指针
;    调用 Rust dracokn_init(magic, mbi) → Ada draco_ada_boot()
; ============================================================

bits 64
section .text
global _start64
extern dracokn_init
extern draco_ada_boot
extern htmlctl_main
extern draco_uart_puts
extern __bss_start
extern __bss_end

_start64:
    cli
    cld

    ; 保存 EFI 传入的参数
    mov r12, rdi            ; magic
    mov r13, rsi            ; boot info
    ; 把 boot-info 指针存入 .data 全局变量，避免 Ada 过程破坏 r13 后丢失
    mov [boot_info_ptr], r13

    ; 建立内核栈 (16 KiB)，16 字节对齐
    mov rsp, stack_top
    and rsp, -16

    ; 清 bss 区（EFI 只加载 PT_LOAD 的 filesz，bss 需自行清零）
    mov rdi, __bss_start
    mov rcx, __bss_end
    sub rcx, rdi
    xor eax, eax
    rep stosb

    ; Rust: dracokn_init(magic: u32, mbi: u32)
    ;   System V: rdi=arg1, rsi=arg2
    mov edi, r12d
    mov esi, r13d
    call dracokn_init

    ; Ada: draco_ada_boot()
    call draco_ada_boot

    ; 诊断: 确认 Ada 已返回
    mov rdi, ada_ret_msg
    mov esi, ada_ret_msg_len
    call draco_uart_puts

    ; HTML 控制面板: 从 .data 全局变量取回 boot-info 指针 (不依赖 r13)
    ; htmlctl_main 解析 ESP 中的 HTML, 渲染 GOP framebuffer,
    ; 接受键盘/串口输入并把 data-cmd 分发到内核命令。此调用不返回。
    mov rdi, [boot_info_ptr]
    call htmlctl_main

.halt:
    cli
    hlt
    jmp .halt

section .data
align 8
boot_info_ptr: dq 0
ada_ret_msg: db "[BOOT64] Ada returned, entering HTML control panel", 13, 10
ada_ret_msg_len: equ $ - ada_ret_msg

section .bss
align 16
stack_bottom:
    resb 16384
stack_top:
