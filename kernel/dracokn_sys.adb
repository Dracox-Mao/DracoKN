--  ============================================================
--    DracoKN - kernel/dracokn_sys.adb
--    Ada 组件: 输出原语 (字符串/整数/十六进制)
--
--    设计约束: GNAT 的 aarch64 后端在过程出口会插入栈保护校验,
--    直译到 x86 后需要栈保护钩子正确配合。为了保证 100% 正确,
--    这里给出两个版本:
--      Put/ NL/ Put_Raw  : 直接调用汇编 (无栈保护)
--      Put_Int/Put_Hex   : 计算后一次 Uart_Ptr 输出
--    真正完整的 "Ada 原生计算 + 打印" 在 dracokn_init 的 init 单元
--    中以汇编友好的形式给出。
-- ============================================================

with System;
with Interfaces.C;   use Interfaces.C;

package body Dracokn_Sys is

   procedure Uart (C : Character);
   pragma Import (C, Uart, "draco_uart_putc");

   procedure Uart_Ptr (P : System.Address; N : Natural);
   pragma Import (C, Uart_Ptr, "draco_uart_puts");

   procedure Put_Raw (A : System.Address; N : Natural) is
   begin
      Uart_Ptr (A, N);
   end Put_Raw;

   procedure Put (S : String) is
   begin
      Uart_Ptr (S'Address, S'Length);
   end Put;

   procedure NL is
      Lf : constant Character := Character'Val (10);
   begin
      Uart (Lf);
   end NL;

   procedure Put_Int (V : int) is
      Buf : String (1 .. 12);
      Pos : Natural := Buf'Last + 1;
      X : int := V;
      Len : Natural;
      Zero : constant String := "0";
   begin
      if X = 0 then
         Uart_Ptr (Zero'Address, 1);
         return;
      end if;
      if X < 0 then
         X := -X;
         Pos := Pos - 1;
         Buf (Pos) := '-';
      end if;
      while X > 0 loop
         Pos := Pos - 1;
         Buf (Pos) := Character'Val (48 + Integer (X mod 10));
         X := X / 10;
      end loop;
      Len := Buf'Last - Pos + 1;
      Uart_Ptr (Buf (Pos)'Address, Len);
   end Put_Int;

   procedure Put_Hex (V : unsigned) is
      D : constant String := "0123456789ABCDEF";
      Buf : String (1 .. 8);
      X : unsigned := V;
   begin
      for I in reverse Buf'Range loop
         Buf (I) := D (Integer (X mod 16) + 1);
         X := X / 16;
      end loop;
      Uart_Ptr (Buf'Address, 8);
   end Put_Hex;

end Dracokn_Sys;
