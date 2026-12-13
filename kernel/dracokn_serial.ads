--  ============================================================
--    DracoKN - kernel/dracokn-serial.ads
--    Ada 组件: 16550 UART 规格 (实现转汇编 boot/libc.asm)
-- ============================================================

package Dracokn_Serial is
   procedure Init;
   procedure Write_Byte (B : Character);
end Dracokn_Serial;
