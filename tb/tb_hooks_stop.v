`timescale 1ns/1ps
`include "uart_params.vh"
// 旁路钩验收：止位旁路钩与粘灯旁路钩都必须接上（BYPASS=0），
// 且止位裁决结果要能驱动粘灯；直通未接则判负。
module tb_hooks_stop;
    reg clk, rst_n;
    reg line_in, wlow, fs, pr;
    wire rej, strict_o, led, sticky_o;

    stop_bypass #(.BYPASS(0)) u_stop (
        .clk(clk), .rst_n(rst_n),
        .stop_line_in(line_in), .stop_window_low(wlow),
        .stop_reject(rej), .stop_strict_o(strict_o)
    );
    sticky_bypass #(.BYPASS(0)) u_led (
        .clk(clk), .rst_n(rst_n), .frame_start(fs),
        .stop_reject(rej), .parity_reject(pr),
        .err_led(led), .sticky_o(sticky_o)
    );

    initial clk = 0;
    always #1 clk = ~clk;

    integer errs;
    reg expect_rej;

    initial begin
        rst_n = 0; line_in = 1; wlow = 0; fs = 0; pr = 0; errs = 0;
        repeat (2) @(negedge clk); rst_n = 1;
        @(negedge clk);

        // 1) 干净止位：采样高、窗口无低拍 -> 放行
        line_in = 1; wlow = 0;
        @(negedge clk);
        if (rej !== 1'b0) begin $display("HOOK_FAIL clean rejected"); errs = errs + 1; end
        $display("HOOK_STOP clean reject=%b strict=%b", rej, strict_o);

        // 2) 采样拍为低 -> 无论口径都拒收
        line_in = 0;
        @(negedge clk);
        if (rej !== 1'b1) begin $display("HOOK_FAIL low sample accepted"); errs = errs + 1; end
        $display("HOOK_STOP low_sample reject=%b", rej);

        // 3) 窗口见低拍、采样高：严格拒收、宽松放行
        line_in = 1; wlow = 1;
        @(negedge clk);
        expect_rej = (`SF_STOP_STRICT != 0);
        $display("HOOK_STOP window_low reject=%b expect=%b policy=%0s",
                 rej, expect_rej, (`SF_STOP_STRICT != 0) ? "strict" : "loose");
        if (rej !== expect_rej) begin $display("HOOK_FAIL window_low mismatch"); errs = errs + 1; end

        // 4) 粘灯随止位拒收亮起
        wlow = 0; line_in = 0;
        @(negedge clk);
        if (rej !== 1'b1 || led !== 1'b1) begin
            $display("HOOK_FAIL sticky did not follow reject rej=%b led=%b", rej, led); errs = errs + 1;
        end
        $display("HOOK_STICKY reject=%b led=%b sticky=%b", rej, led, sticky_o);

        if (errs == 0) $display("TB_PASS hooks_stop");
        else           $display("TB_FAIL hooks_stop errs=%0d", errs);
        $finish;
    end
endmodule
