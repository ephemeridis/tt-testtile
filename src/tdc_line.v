/*
 * Copyright (c) 2026
 * SPDX-License-Identifier: Apache-2.0
 *
 * Delay line for the supply sensor: a coarse prefix of 0..14 dlyb_1 cells
 * (selected in steps of 2) followed by a 64-stage inv_1 window. w[i] is the
 * output of window stage i, i.e. `in` after the prefix and i+1 inversions.
 * Instances are named sup.line.* and excluded from resizing (config.json).
 */
`ifdef RTL_SIM
`timescale 1ns / 1ps
`endif
`default_nettype none

module tdc_line #(
    parameter real STAGE_NS = 0.12,  // RTL_SIM only
    parameter real DLY_NS   = 1.30   // RTL_SIM only
) (
    input  wire        in,
    input  wire [2:0]  psel,
    output wire [63:0] w
);
`ifdef RTL_SIM
  reg [63:0] wr;
  initial wr = 64'h5555_5555_5555_5555;
  genvar i;
  generate
    for (i = 0; i < 64; i = i + 1) begin : st
      always @(in) wr[i] <= #(psel * 2 * DLY_NS + (i + 1) * STAGE_NS) in ^ ((i + 1) % 2);
    end
  endgenerate
  assign w = wr;
`else
  wire [14:0] p;
  assign p[0] = in;
  genvar i;
  generate
    for (i = 1; i <= 14; i = i + 1) begin : coarse
      (* keep *) gf180mcu_fd_sc_mcu7t5v0__dlyb_1 d (.I(p[i-1]), .Z(p[i]));
    end
  endgenerate

  // 8:1 prefix select as an explicit mux2 tree
  wire [3:0] m1;
  wire [1:0] m2;
  wire       pre;
  generate
    for (i = 0; i < 4; i = i + 1) begin : l1
      (* keep *) gf180mcu_fd_sc_mcu7t5v0__mux2_2 m (.I0(p[4*i]), .I1(p[4*i+2]), .S(psel[0]), .Z(m1[i]));
    end
    for (i = 0; i < 2; i = i + 1) begin : l2
      (* keep *) gf180mcu_fd_sc_mcu7t5v0__mux2_2 m (.I0(m1[2*i]), .I1(m1[2*i+1]), .S(psel[1]), .Z(m2[i]));
    end
  endgenerate
  (* keep *) gf180mcu_fd_sc_mcu7t5v0__mux2_2 m3 (.I0(m2[0]), .I1(m2[1]), .S(psel[2]), .Z(pre));

  wire [64:0] n;
  assign n[0] = pre;
  generate
    for (i = 0; i < 64; i = i + 1) begin : win
      (* keep *) gf180mcu_fd_sc_mcu7t5v0__inv_1 g (.I(n[i]), .ZN(n[i+1]));
    end
  endgenerate
  assign w = n[64:1];
`endif
endmodule
