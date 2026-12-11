`include "uart_params.vh"
// 合装顶层：节拍 + 发送 + 接收 + 奇偶 + 断流 + 四只空钩
module uart_top (
    input  wire       clk,
    input  wire       rst_n,
    input  wire       tx_start,
    input  wire [7:0] tx_data,
    input  wire       use_parity,
    input  wire       odd_mode,
    input  wire       loopback,
    input  wire       ext_line_in,
    output wire       line_out,
    output wire       tx_busy,
    output wire       tx_done,
    output wire [7:0] rx_data,
    output wire       rx_busy,
    output wire       rx_done,
    output wire       rx_valid,
    output wire       frame_err,
    output wire       parity_err,
    output wire       break_seen,
    output wire       sticky,
    output wire       stop_reject_o,
    output wire       stop_sample_o,
    output wire       stop_window_low_o
);
    wire tick;
    wire parity_bit;
    wire line_rx;
    wire mid_p;
    wire [7:0] lane_a, lane_b;

    baud_gen u_baud (
        .clk(clk), .rst_n(rst_n), .enable(1'b1), .tick(tick)
    );

    parity_unit u_par (
        .data(tx_data), .odd_mode(odd_mode), .parity_bit(parity_bit)
    );

    uart_tx u_tx (
        .clk(clk), .rst_n(rst_n), .tick(tick), .start(tx_start),
        .data(tx_data), .parity_bit(parity_bit), .use_parity(use_parity),
        .busy(tx_busy), .line_out(line_out), .done(tx_done)
    );

    assign line_rx = loopback ? line_out : ext_line_in;

    mid_pulse u_mid (
        .clk(clk), .rst_n(rst_n), .pulse_in(tx_start), .pulse_out(mid_p)
    );

    // 止位旁路钩：默认接上（BYPASS=0），按编译期口径裁止位。
    wire stop_reject_w;
    wire stop_strict_w;
    wire stop_sample_w;
    wire stop_window_low_w;
    wire rx_valid_w;
    wire frame_start_w;

    stop_bypass #(.BYPASS(0)) u_stop (
        .clk(clk), .rst_n(rst_n),
        .stop_line_in(line_rx),
        .stop_window_low(stop_window_low_w),
        .stop_reject(stop_reject_w), .stop_strict_o(stop_strict_w)
    );

    uart_rx u_rx (
        .clk(clk), .rst_n(rst_n), .tick(tick), .line_in(line_rx),
        .use_parity(use_parity), .expect_odd(odd_mode),
        .stop_reject_i(stop_reject_w),
        .busy(rx_busy), .data(rx_data), .frame_err(frame_err),
        .parity_err(parity_err), .done(rx_done), .rx_valid(rx_valid_w),
        .frame_start(frame_start_w),
        .stop_window_low(stop_window_low_w), .stop_sample(stop_sample_w)
    );

    assign rx_valid        = rx_valid_w;
    assign stop_reject_o   = stop_reject_w;
    assign stop_sample_o   = stop_sample_w;
    assign stop_window_low_o = stop_window_low_w;

    wire [7:0] hold_count;
    wire [3:0] accepted_id;
    wire       batch_reject;

    break_watch u_brk (
        .clk(clk), .rst_n(rst_n), .line_in(line_rx), .break_seen(break_seen),
        .hold_count(hold_count)
    );

    // 粘灯旁路钩：默认接上（BYPASS=0），与止位口径联动。
    // 用已寄存的 frame_err / parity_err 作判灭依据，避免把数据位低电平误当止位拒收。
    sticky_bypass #(.BYPASS(0)) u_sticky (
        .clk(clk), .rst_n(rst_n),
        .frame_start(frame_start_w),
        .stop_reject(frame_err),
        .parity_reject(parity_err),
        .err_led(), .sticky_o(sticky)
    );

    dual_lane u_dual (
        .clk(clk), .rst_n(rst_n), .a_in(tx_data), .b_in(rx_data),
        .a_out(lane_a), .b_out(lane_b)
    );

    batch_lane u_batch (
        .clk(clk), .rst_n(rst_n), .pack_id(4'd1), .pack_bad(1'b0),
        .accepted_id(accepted_id), .reject(batch_reject)
    );
endmodule
