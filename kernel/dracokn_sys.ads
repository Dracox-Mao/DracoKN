--  ============================================================
--    DracoKN - kernel/dracokn-sys.ads
--    Ada 组件: syscall 输出原语规格
-- ============================================================

with Interfaces.C;   use Interfaces.C;
with System;

package Dracokn_Sys is
   procedure Put (S : String);
   procedure Put_Raw (A : System.Address; N : Natural);
   procedure NL;
   procedure Put_Int (V : Interfaces.C.int);
   procedure Put_Hex (V : Interfaces.C.unsigned);
end Dracokn_Sys;
