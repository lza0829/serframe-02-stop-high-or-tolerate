`timescale 1ns/1ps
`include "uart_params.vh"
// 止位裁决夹具：干净对照 + 四档止位窗口毛刺（较短/较长 × 前段/后段）。
// 止位窗口（进入 S_STOP 后到采样拍之前）共 3 拍：s=0,1,2；采样拍为 s=3。
// 毛刺一律落在 s=0..2，绝不覆盖采样拍，用来区分“严格看窗口”与“宽松只看采样拍”。
module tb_uart_stopbit;
    reg clk, rst_n, start;
    reg [7:0] din;
    reg ext;
    wire line, tx_busy, tx_done, rx_busy, rx_done, ferr, perr, brk, sticky;
    wire rx_valid, stop_rej, stop_samp, stop_wlow;
    wire [7:0] dout;

    uart_top dut (
        .clk(clk), .rst_n(rst_n), .tx_start(start), .tx_data(din),
        .use_parity(1'b1), .odd_mode(1'b0), .loopback(1'b0), .ext_line_in(ext),
        .line_out(line), .tx_busy(tx_busy), .tx_done(tx_done),
        .rx_data(dout), .rx_busy(rx_busy), .rx_done(rx_done), .rx_valid(rx_valid),
        .frame_err(ferr), .parity_err(perr), .break_seen(brk), .sticky(sticky),
        .stop_reject_o(stop_rej), .stop_sample_o(stop_samp), .stop_window_low_o(stop_wlow)
    );

    initial clk = 0;
    always #1 clk = ~clk;
    wire tick = dut.u_baud.tick;

    integer errs;
    integer b_count, c_count;
    reg cap_valid, cap_ferr, cap_sticky;
    reg [7:0] cap_data;
    reg [7:0] want;

    // 期望：毛刺样本是否收下，完全由编译期止位口径决定。
    localparam WANT_GLITCH = (`SF_STOP_STRICT != 0) ? 1'b0 : 1'b1;
    localparam WANT_CLEAN  = 1'b1;

    task tickwait;
        begin
            @(posedge clk);
            while (!tick) @(posedge clk);
            @(negedge clk);
        end
    endtask

    // 发一帧；g_start = -1 表示干净无毛刺，否则在止位窗口 [g_start, g_start+g_len) 拉低。
    task send_frame;
        input [7:0] b;
        input integer g_start;
        input integer g_len;
        integer i;
        integer s;
        reg par;
        begin
            par = ^b;
            ext = 1;
            repeat (3) @(negedge clk);
            tickwait;                 // 对齐到节拍
            ext = 0;                  // 起位
            for (i = 0; i < 8; i = i + 1) begin
                tickwait;
                ext = b[i];
            end
            tickwait; ext = par;      // 校验位
            tickwait; ext = 1;        // 进入止位窗口，先拉高
            // 止位窗口 4 拍：s=0..2 预采样，s=3 采样拍
            for (s = 0; s < 4; s = s + 1) begin
                if (g_start >= 0 && s >= g_start && s < g_start + g_len)
                    ext = 0;
                else
                    ext = 1;
                @(posedge clk);
                @(negedge clk);
            end
            // 采样拍后一拍，把寄存器值抄下来；粘灯再迟一拍
            @(posedge clk);
            cap_valid = rx_valid;
            cap_ferr  = ferr;
            cap_data  = dout;
            @(posedge clk);
            cap_sticky = sticky;
            b_count = b_count + 1;
        end
    endtask

    task expect_accept;
        input [8*24-1:0] label;
        input [7:0] b;
        input integer g_start;
        input integer g_len;
        input integer want_accept;
        begin
            send_frame(b, g_start, g_len);
            c_count = c_count + 1;
            $display("STOP_SAMPLE %0s start=%0d len=%0d accept=%0d data=%02h ferr=%0d sticky=%0d want=%0d",
                     label, g_start, g_len, cap_valid, cap_data, cap_ferr, cap_sticky, want_accept);
            if (cap_valid !== want_accept) begin
                $display("STOP_MISMATCH %0s accept=%0d want=%0d", label, cap_valid, want_accept);
                errs = errs + 1;
            end
            // 粘灯与止位口径同边：收下则不应被止位钉亮；拒收则粘灯必须亮起
            if (want_accept && cap_sticky) begin
                $display("STOP_STICKY_BAD %0s accepted but sticky lit", label);
                errs = errs + 1;
            end
            if (!want_accept && !cap_sticky) begin
                $display("STOP_STICKY_BAD %0s rejected but sticky dark", label);
                errs = errs + 1;
            end
            if (want_accept && (cap_data !== b || cap_ferr)) begin
                $display("STOP_BYTE_BAD %0s data=%02h want=%02h ferr=%0d", label, cap_data, b, cap_ferr);
                errs = errs + 1;
            end
            if (!want_accept && !cap_ferr) begin
                $display("STOP_NO_ERRMARK %0s rejected but frame_err=0", label);
                errs = errs + 1;
            end
        end
    endtask

    initial begin
        rst_n = 0; start = 0; din = 0; ext = 1;
        errs = 0; b_count = 0; c_count = 0;
        repeat (4) @(negedge clk);
        rst_n = 1;
        repeat (2) @(negedge clk);

        // 干净对照：两种口径都必须收下
        expect_accept("clean", 8'hA5, -1, 0, WANT_CLEAN);

        // 四档毛刺：短毛刺落在前段/后段，长毛刺落在前段/后段
        if (WANT_GLITCH) $display("STOP_POLICY loose");
        else             $display("STOP_POLICY strict");
        expect_accept("short_glitch_front", 8'h3C, 0, 1, WANT_GLITCH);
        expect_accept("long_glitch_front",  8'h5A, 0, 2, WANT_GLITCH);
        expect_accept("short_glitch_back",  8'hC3, 2, 1, WANT_GLITCH);
        expect_accept("long_glitch_back",   8'h96, 1, 2, WANT_GLITCH);

        $display("STOP_FRAMES %0d", b_count);
        if (errs == 0) $display("TB_PASS stopbit");
        else           $display("TB_FAIL stopbit errs=%0d", errs);
        $finish;
    end
endmodule
