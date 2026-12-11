`include "uart_params.vh"
// 粘灯旁路钩：默认直通未接，选配后由止位口径驱动粘灯。
// 直通态（BYPASS=1）会把粘灯钉死不起，使页面与收字结果脱节——验收须接上。
// MODE：0 = 粘错保持（任一错被粘住），1 = 粘错只认当帧（每帧起位清拍）。
module sticky_bypass #(
    parameter integer BYPASS = 1
) (
    input  wire clk,
    input  wire rst_n,
    input  wire frame_start,     // 起位脉冲
    input  wire stop_reject,     // 止位口径判灭
    input  wire parity_reject,   // 奇偶判灭
    output wire err_led,
    output wire sticky_o
);
    wire live = !BYPASS;
    wire clear = live && (`SF_STICKY_MODE == 1) && frame_start;
    wire err   = live && (`SF_STICKY_MODE == 1) && stop_reject;   // 只认当帧
    wire err_h = live && (`SF_STICKY_MODE == 0) && (stop_reject | parity_reject);

    reg sticky;
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) sticky <= 1'b0;
        else if (clear) sticky <= 1'b0;
        else if (err_h) sticky <= 1'b1;
        else if (err)   sticky <= stop_reject;
    end

    assign sticky_o = sticky;
    assign err_led  = live && (sticky || stop_reject || parity_reject);
endmodule
