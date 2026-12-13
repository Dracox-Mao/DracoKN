--  ============================================================
--    DracoKN - kernel/dracokn-serial.adb
--    Ada 组件: 串口 (委托汇编实现, 本单元保持极小栈帧)
-- ============================================================

package body Dracokn_Serial is

   procedure Dra_Serial_Init;
   pragma Import (C, Dra_Serial_Init, "draco_serial_init");

   procedure Dra_Uart_Putc (C : Character);
   pragma Import (C, Dra_Uart_Putc, "draco_uart_putc");

   procedure Init is
   begin
      Dra_Serial_Init;
   end Init;

   procedure Write_Byte (B : Character) is
   begin
      Dra_Uart_Putc (B);
   end Write_Byte;

end Dracokn_Serial;
