`include "uart_params.vh"
// 接收采样：找下降起位后中位采样
// 止位口径经旁路钩（stop_bypass）裁决：严格看整个止位窗口，宽松只看止位采样拍。
module uart_rx (
    input  wire       clk,
    input  wire       rst_n,
    input  wire       tick,
    input  wire       line_in,
    input  wire       use_parity,
    input  wire       expect_odd,
    input  wire       stop_reject_i,   // 止位旁路钩的组合裁决
    output reg        busy,
    output reg [7:0]  data,
    output reg        frame_err,
    output reg        parity_err,
    output reg        done,
    output reg        rx_valid,        // 本帧可收（done 且止位放行）
    output reg        frame_start,     // 起位检出脉冲，供粘灯清拍
    output reg        stop_window_low, // 止位窗口内出现过低拍（与口径无关的记录）
    output reg        stop_sample      // 止位采样拍电平
);
    reg [3:0] state;
    reg [7:0] shift;
    reg [3:0] bit_idx;
    reg       saw_start;
    reg       sample_par;

    localparam S_IDLE  = 4'd0;
    localparam S_START = 4'd1;
    localparam S_DATA  = 4'd2;
    localparam S_PAR   = 4'd3;
    localparam S_STOP  = 4'd4;

    wire calc_par = expect_odd ? ~(^shift) : ^(shift);

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state           <= S_IDLE;
            busy            <= 1'b0;
            data            <= 8'h00;
            frame_err       <= 1'b0;
            parity_err      <= 1'b0;
            done            <= 1'b0;
            rx_valid        <= 1'b0;
            frame_start     <= 1'b0;
            shift           <= 8'h00;
            bit_idx         <= 4'd0;
            saw_start       <= 1'b0;
            sample_par      <= 1'b0;
            stop_window_low <= 1'b0;
            stop_sample     <= 1'b1;
        end else begin
            done        <= 1'b0;
            rx_valid    <= 1'b0;
            frame_start <= 1'b0;
            // 每帧起位阶段清掉上一帧的止位窗口记录
            if (state == S_IDLE) stop_window_low <= 1'b0;
            case (state)
                S_IDLE: begin
                    busy <= 1'b0;
                    if (!line_in) begin
                        busy        <= 1'b1;
                        frame_start <= 1'b1;
                        saw_start   <= 1'b1;
                        bit_idx     <= 4'd0;
                        state       <= S_START;
                    end
                end
                S_START: if (tick) begin
                    // 中位应仍为低
                    if (line_in) begin
                        frame_err <= 1'b1;
                        busy      <= 1'b0;
                        state     <= S_IDLE;
                    end else state <= S_DATA;
                end
                S_DATA: if (tick) begin
                    shift <= {line_in, shift[7:1]};
                    if (bit_idx == 4'd7) begin
                        bit_idx <= 4'd0;
                        state   <= use_parity ? S_PAR : S_STOP;
                    end else bit_idx <= bit_idx + 1'b1;
                end
                S_PAR: if (tick) begin
                    sample_par <= line_in;
                    state      <= S_STOP;
                end
                S_STOP: if (tick) begin
                    stop_sample <= line_in;
                    frame_err   <= stop_reject_i;
                    rx_valid    <= ~stop_reject_i;
                    parity_err  <= use_parity ? (sample_par != calc_par) : 1'b0;
                    data        <= shift;
                    done        <= 1'b1;
                    busy        <= 1'b0;
                    state       <= S_IDLE;
                end else begin
                    // 采样拍之前，止位窗口内的任何低拍都记下
                    if (!line_in) stop_window_low <= 1'b1;
                end
                default: state <= S_IDLE;
            endcase
        end
    end
endmodule
