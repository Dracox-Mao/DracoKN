--  ============================================================
--    DracoKN - kernel/dracokn_boot.adb
--    Ada 组件: 导出给汇编外壳的最小入口
--    只做一次尾调用转入 DracoKN_Init, 保证本单元栈帧极小
--    (aarch64 后端给大栈帧会插入 stack-probing, x86 无对应指令)
-- ============================================================

with DracoKN_Init;

procedure DracoKN_Boot is
begin
   DracoKN_Init;
   --  Demo 完成后正常返回给汇编外壳，由外壳转入 HTML 控制面板交互循环。
   --  旧版此处为 "loop null" 死循环，会阻止后续控制面接管。
end DracoKN_Boot;
