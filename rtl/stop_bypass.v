`include "uart_params.vh"
// 止位旁路钩：默认直通未接；由选用策略决定止位口径。
// 直通态（BYPASS=1）把一切止位都放过，且不携带窗口低拍记录，页面口径会与
// 收字结果脱节——验收要求此钩接上（BYPASS=0）。
//
// 口径由 SF_STOP_STRICT 选定：
//   1（严格 / 高电平才收束）：止位窗口内任一拍为低即拒收（再看采样拍）
//   0（宽松 / 毛刺可过）      ：只认止位采样拍，窗口内短暂毛刺不单独阻拦
module stop_bypass #(
    parameter integer BYPASS = 1
) (
    input  wire clk,
    input  wire rst_n,
    input  wire stop_line_in,     // 止位采样拍当刻的线上电平
    input  wire stop_window_low,  // 止位窗口内出现过低拍（寄存器）
    output wire stop_reject,      // 高 = 本帧止位不合格，须拒收
    output wire stop_strict_o
);
    wire strict = (`SF_STOP_STRICT != 0);
    assign stop_strict_o = BYPASS ? 1'b0 : strict;
    assign stop_reject   = BYPASS ? 1'b0
                                   : (strict ? (stop_window_low | !stop_line_in)
                                             :  !stop_line_in);
endmodule
