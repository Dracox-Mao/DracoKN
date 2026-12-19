--  ============================================================
--    DracoKN - kernel/dracokn_init.adb
--    Ada 组件: 内核初始化与三语言协同演示
--      * Ada   : 素数统计、斐波那契、字符串格式化
--      * ASM   : `draco_mul32` 硬件乘法、`draco_serial_init`
--      * Rust  : `dracokn_rust_alive` 回调
--    GNAT 共用 stdcall 名字; 只用 O0 生成, 确保翻译为 x86 后栈帧一致
-- ============================================================

with Dracokn_Sys;
with Interfaces.C;   use Interfaces.C;

procedure DracoKN_Init is

   function Mul32 (A : unsigned; B : unsigned) return unsigned;
   pragma Import (C, Mul32, "draco_mul32");

   function Rust_Alive return unsigned;
   pragma Import (C, Rust_Alive, "dracokn_rust_alive");

   procedure Thanks;
   pragma Import (C, Thanks, "dracokn_thanks");

   procedure Serial_Init;
   pragma Import (C, Serial_Init, "draco_serial_init");

   R     : unsigned;
   A     : unsigned := 0;
   B     : unsigned := 1;
   T     : unsigned;
   Cnt   : int := 0;
   Prime : Boolean;

begin
   Serial_Init;

   Dracokn_Sys.Put ("+--------------------------------------+");
   Dracokn_Sys.NL;
   Dracokn_Sys.Put ("|   D r a c o K N   K e r n e l        |");
   Dracokn_Sys.NL;
   Dracokn_Sys.Put ("|   Ada x Rust x Assembly  ::  v0.1    |");
   Dracokn_Sys.NL;
   Dracokn_Sys.Put ("+--------------------------------------+");
   Dracokn_Sys.NL;
   Dracokn_Sys.NL;

   Dracokn_Sys.Put ("[ADA]  Ada runtime online: primitives ready");
   Dracokn_Sys.NL;

   --  Ada -> Rust 回调
   R := Rust_Alive;
   Dracokn_Sys.Put ("[ADA]  Rust returned magic: ");
   Dracokn_Sys.Put_Hex (R);
   Dracokn_Sys.NL;

   --  Ada -> Rust: 内核内置鸣谢 (dracokn_thanks)
   Thanks;
   Dracokn_Sys.NL;

   --  Ada -> 汇编
   R := Mul32 (123, 456);
   Dracokn_Sys.Put ("[ADA]  ASM draco_mul32(123,456) = ");
   Dracokn_Sys.Put_Int (int (R));
   Dracokn_Sys.NL;

   --  Ada 计算素数个数
   Cnt := 0;
   for N in 2 .. 50 loop
      Prime := True;
      for D in 2 .. N / 2 loop
         if N mod D = 0 then
            Prime := False;
            exit;
         end if;
      end loop;
      if Prime then
         Cnt := Cnt + 1;
      end if;
   end loop;
   Dracokn_Sys.Put ("[ADA]  primes below 50 = ");
   Dracokn_Sys.Put_Int (Cnt);
   Dracokn_Sys.NL;

   --  Ada 计算斐波那契
   A := 0;
   B := 1;
   Dracokn_Sys.Put ("[ADA]  fibonacci(12) = ");
   for I in 1 .. 12 loop
      T := A;
      A := A + B;
      B := T;
   end loop;
   Dracokn_Sys.Put_Int (int (A));
   Dracokn_Sys.NL;
   Dracokn_Sys.NL;

   Dracokn_Sys.Put ("[ADA]  DracoKN kernel demo finished, handing control to HTML panel.");
   Dracokn_Sys.NL;

   --  演示完成后返回给汇编外壳，由外壳转入 HTML 控制面板交互循环。
   --  旧版此处为 "loop null" 死循环，会阻止后续控制面接管。
end DracoKN_Init;
