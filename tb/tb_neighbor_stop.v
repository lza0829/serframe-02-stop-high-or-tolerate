`timescale 1ns/1ps
`include "uart_params.vh"
// 邻线止位会话：甲槽与乙槽各自独立接收一条干净止位帧，止位口径相同但读数互不串。
// 用于邻线页确认并发读取时两槽的止位采样各自独立。
module tb_neighbor_stop;
    reg clk, rst_n;

    reg ext_a, ext_b;
    wire busy_a, busy_b, done_a, done_b, ferr_a, ferr_b, perr_a, perr_b;
    wire valid_a, valid_b, rej_a, rej_b, samp_a, samp_b, wlow_a, wlow_b;
    wire [7:0] data_a, data_b;
    wire la, lb, tba, tbb, tda, tdb, brka, brkb, sta, stb;

    uart_top dut_a (
        .clk(clk), .rst_n(rst_n), .tx_start(1'b0), .tx_data(8'h00),
        .use_parity(1'b1), .odd_mode(1'b0), .loopback(1'b0), .ext_line_in(ext_a),
        .line_out(la), .tx_busy(tba), .tx_done(tda),
        .rx_data(data_a), .rx_busy(busy_a), .rx_done(done_a), .rx_valid(valid_a),
        .frame_err(ferr_a), .parity_err(perr_a), .break_seen(brka), .sticky(sta),
        .stop_reject_o(rej_a), .stop_sample_o(samp_a), .stop_window_low_o(wlow_a)
    );
    uart_top dut_b (
        .clk(clk), .rst_n(rst_n), .tx_start(1'b0), .tx_data(8'h00),
        .use_parity(1'b1), .odd_mode(1'b0), .loopback(1'b0), .ext_line_in(ext_b),
        .line_out(lb), .tx_busy(tbb), .tx_done(tdb),
        .rx_data(data_b), .rx_busy(busy_b), .rx_done(done_b), .rx_valid(valid_b),
        .frame_err(ferr_b), .parity_err(perr_b), .break_seen(brkb), .sticky(stb),
        .stop_reject_o(rej_b), .stop_sample_o(samp_b), .stop_window_low_o(wlow_b)
    );

    initial clk = 0;
    always #1 clk = ~clk;
    wire tick = dut_a.u_baud.tick; // 两槽共用节拍源，便于并发对读

    integer errs;
    reg ca_valid, cb_valid, ca_ferr, cb_ferr;
    reg [7:0] ca_data, cb_data;
    reg ca_hit, cb_hit;

    always @(posedge clk) begin
        if (done_a) begin ca_valid <= valid_a; ca_ferr <= ferr_a; ca_data <= data_a; ca_hit <= 1'b1; end
        if (done_b) begin cb_valid <= valid_b; cb_ferr <= ferr_b; cb_data <= data_b; cb_hit <= 1'b1; end
    end

    task tickwait;
        begin
            @(posedge clk);
            while (!tick) @(posedge clk);
            @(negedge clk);
        end
    endtask

    task drive_pair;
        input [7:0] ba;
        input [7:0] bb;
        integer i;
        reg pa, pb;
        begin
            pa = ^ba; pb = ^bb;
            ext_a = 1; ext_b = 1;
            repeat (3) @(negedge clk);
            tickwait;
            ext_a = 0; ext_b = 0;
            for (i = 0; i < 8; i = i + 1) begin
                tickwait;
                ext_a = ba[i];
                ext_b = bb[i];
            end
            tickwait; ext_a = pa; ext_b = pb;
            tickwait; ext_a = 1; ext_b = 1;
            // 等两槽各自 done（并发接收）
            fork
                begin : wait_a
                    integer t;
                    for (t = 0; t < 40 && !ca_hit; t = t + 1) @(negedge clk);
                end
                begin : wait_b
                    integer t;
                    for (t = 0; t < 40 && !cb_hit; t = t + 1) @(negedge clk);
                end
            join
            repeat (2) @(negedge clk);
        end
    endtask

    initial begin
        rst_n = 0; ext_a = 1; ext_b = 1; errs = 0;
        ca_hit = 0; cb_hit = 0;
        repeat (4) @(negedge clk); rst_n = 1;
        repeat (2) @(negedge clk);

        drive_pair(8'h11, 8'hAA);
        $display("NEIGHBOR_SLOT a_accept=%0d a_data=%02h a_samp=%0d a_wlow=%0d",
                 ca_valid, ca_data, samp_a, wlow_a);
        $display("NEIGHBOR_SLOT b_accept=%0d b_data=%02h b_samp=%0d b_wlow=%0d",
                 cb_valid, cb_data, samp_b, wlow_b);
        if (!ca_valid || ca_ferr || ca_data !== 8'h11) begin $display("NEIGHBOR_FAIL a"); errs = errs + 1; end
        if (!cb_valid || cb_ferr || cb_data !== 8'hAA) begin $display("NEIGHBOR_FAIL b"); errs = errs + 1; end
        if (ca_data === cb_data) begin $display("NEIGHBOR_FAIL merged a==b"); errs = errs + 1; end

        if (errs == 0) $display("TB_PASS neighbor_stop");
        else           $display("TB_FAIL neighbor_stop errs=%0d", errs);
        $finish;
    end
endmodule
