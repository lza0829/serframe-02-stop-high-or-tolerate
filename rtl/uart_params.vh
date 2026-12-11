`ifndef SERFRAME_PARAMS
`define SERFRAME_PARAMS
`define SF_CLK_HZ     48
`define SF_BAUD_DIV   4
`define SF_DATA_BITS  8
`define SF_STOP_BITS  1

// 止位口径：1 = 高电平才收束（止位窗口内任何低拍都拒收此帧）
//           0 = 毛刺可过（只认止位采样拍，窗口内短暂毛刺不单独阻拦）
// 由脚本用 -DSF_STOP_STRICT=0/1 覆盖；默认严格。
`ifndef SF_STOP_STRICT
`define SF_STOP_STRICT 1
`endif

// 粘灯口径：0 = 粘错保持，1 = 粘错只认当帧（起位清拍）。
`ifndef SF_STICKY_MODE
`define SF_STICKY_MODE 0
`endif
`endif
