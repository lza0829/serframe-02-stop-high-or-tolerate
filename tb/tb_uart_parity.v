`timescale 1ns/1ps
`include "uart_params.vh"
// 奇偶裁定：常规偶/奇用例 + 一条止位毛刺用例。
// 止位毛刺用例须与当前止位口径同边：
//   严格口径：该帧被拒收（判灭），奇偶裁定随之判灭；
//   宽松口径：该帧收下且奇偶无误（判绿）。
// 数据位、起位表现不变。
module tb_uart_parity;
    reg clk, rst_n;
    reg ext;
    reg use_par, odd_mode;
    wire line, tx_busy, tx_done, rx_busy, rx_done, ferr, perr, brk, sticky;
    wire rx_valid, stop_rej, stop_samp, stop_wlow;
    wire [7:0] dout;

    uart_top dut (
        .clk(clk), .rst_n(rst_n), .tx_start(1'b0), .tx_data(8'h00),
        .use_parity(use_par), .odd_mode(odd_mode), .loopback(1'b0), .ext_line_in(ext),
        .line_out(line), .tx_busy(tx_busy), .tx_done(tx_done),
        .rx_data(dout), .rx_busy(rx_busy), .rx_done(rx_done), .rx_valid(rx_valid),
        .frame_err(ferr), .parity_err(perr), .break_seen(brk), .sticky(sticky),
        .stop_reject_o(stop_rej), .stop_sample_o(stop_samp), .stop_window_low_o(stop_wlow)
    );

    initial clk = 0;
    always #1 clk = ~clk;
    wire tick = dut.u_baud.tick;

    localparam WANT_GLITCH = (`SF_STOP_STRICT != 0) ? 1'b0 : 1'b1;

    integer errs;
    reg cap_valid, cap_ferr, cap_perr;
    reg [7:0] cap_data;

    task tickwait;
        begin
            @(posedge clk);
            while (!tick) @(posedge clk);
            @(negedge clk);
        end
    endtask

    // b: 数据；pbit: 线上校验电平（可故意给错）；g_len: 止位窗口毛刺拍数（0=干净）
    task drive_frame;
        input [7:0] b;
        input pbit;
        input integer g_len;
        integer i;
        integer s;
        begin
            ext = 1;
            repeat (3) @(negedge clk);
            tickwait;
            ext = 0;
            for (i = 0; i < 8; i = i + 1) begin
                tickwait;
                ext = b[i];
            end
            tickwait; ext = pbit;
            tickwait; ext = 1;        // 止位窗口起
            for (s = 0; s < 4; s = s + 1) begin
                if (g_len > 0 && s < g_len) ext = 0;
                else                        ext = 1;
                @(posedge clk);
                @(negedge clk);
            end
            @(posedge clk);
            cap_valid = rx_valid;
            cap_ferr  = ferr;
            cap_perr  = perr;
            cap_data  = dout;
        end
    endtask

    task check;
        input [8*20-1:0] label;
        input want_valid;
        input [7:0] want_data;
        input want_perr;
        begin
            $display("PARITY_CASE %0s accept=%0d data=%02h fe=%0d pe=%0d want_accept=%0d want_pe=%0d",
                     label, cap_valid, cap_data, cap_ferr, cap_perr, want_valid, want_perr);
            if (cap_valid !== want_valid) begin
                $display("PARITY_MISMATCH %0s", label); errs = errs + 1;
            end
            if (want_valid && (cap_data !== want_data || cap_ferr)) begin
                $display("PARITY_BYTE_BAD %0s", label); errs = errs + 1;
            end
            if (cap_perr !== want_perr) begin
                $display("PARITY_FLAG_BAD %0s pe=%0d want=%0d", label, cap_perr, want_perr); errs = errs + 1;
            end
            if (!want_valid && !cap_ferr) begin
                $display("PARITY_NO_ERRMARK %0s", label); errs = errs + 1;
            end
        end
    endtask

    initial begin
        rst_n = 0; use_par = 1; odd_mode = 0; ext = 1; errs = 0;
        repeat (4) @(negedge clk); rst_n = 1;
        repeat (2) @(negedge clk);

        // 偶校验正常（A5 偶校验位 = 0）
        odd_mode = 0;
        drive_frame(8'hA5, ^8'hA5, 0);
        check("even_ok", 1'b1, 8'hA5, 1'b0);

        // 奇校验正常（12 奇校验位 = ~^12）
        odd_mode = 1;
        drive_frame(8'h12, ~(^8'h12), 0);
        check("odd_ok", 1'b1, 8'h12, 1'b0);

        // 奇偶错：偶模式给错校验位，字节仍收下，但奇偶判灭
        odd_mode = 0;
        drive_frame(8'h55, ~(^8'h55), 0);
        check("parity_bad", 1'b1, 8'h55, 1'b1);

        // 止位毛刺用例：奇偶位给对，毛刺长度 1 拍
        odd_mode = 0;
        drive_frame(8'h96, ^8'h96, 1);
        if (WANT_GLITCH)
            $display("PARITY_GLITCH policy=loose accept=%0d fe=%0d pe=%0d window_low=%0d",
                     cap_valid, cap_ferr, cap_perr, stop_wlow);
        else
            $display("PARITY_GLITCH policy=strict accept=%0d fe=%0d pe=%0d window_low=%0d",
                     cap_valid, cap_ferr, cap_perr, stop_wlow);
        if (WANT_GLITCH) begin
            // 宽松：毛刺帧照收，奇偶判绿
            if (!cap_valid || cap_ferr || cap_perr) begin
                $display("PARITY_GLITCH_FAIL loose expect accept"); errs = errs + 1;
            end
        end else begin
            // 严格：毛刺帧被拒收，奇偶裁定判灭
            if (cap_valid || !cap_ferr) begin
                $display("PARITY_GLITCH_FAIL strict expect reject"); errs = errs + 1;
            end
        end

        if (errs == 0) $display("TB_PASS parity");
        else           $display("TB_FAIL parity errs=%0d", errs);
        $finish;
    end
endmodule
