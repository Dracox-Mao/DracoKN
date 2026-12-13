/* ============================================================
 *  DracoKN - boot/fixup.s
 *  汇编组件: 把 AArch64 汇编源码里的 x86 采样重定位改写成标准 ELF32
 *    R_X86_64_PC32(2)  ->  R_386_PC32(2)
 *    R_X86_64_32 (10)  ->  R_386_32   (1)
 *  用法: objcopy -I elf64-little -O binary --only-section=.rela.text
 *        生成的原始重定位流, 每 24 字节一条 (offset8 type8 addend8)
 *  参数: fixup_rela(ptr, count)  ptr 指向重定位流, 原地修改
 *  返回: 0 成功
 * ============================================================ */

.text
.globl fixup_rela
fixup_rela:
    push %ebp
    movl %esp, %ebp
    push %ebx
    push %esi
    push %edi

    movl 8(%ebp), %esi      /* r = ptr */
    movl 12(%ebp), %ecx     /* count */

.loop:
    test %ecx, %ecx
    jz .done

    movl 4(%esi), %eax      /* type = r->r_info & 0xffffffff */
    cmpl $2, %eax
    je .pc32
    cmpl $10, %eax
    je .abs32
    jmp .next
.pc32:
    movl $2, %eax
    jmp .store
.abs32:
    movl $1, %eax
.store:
    movl %eax, 4(%esi)
.next:
    addl $24, %esi
    decl %ecx
    jmp .loop

.done:
    xorl %eax, %eax
    pop %edi
    pop %esi
    pop %ebx
    leave
    ret
