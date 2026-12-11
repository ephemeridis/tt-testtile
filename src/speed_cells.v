/*
 * Copyright (c) 2026
 * SPDX-License-Identifier: Apache-2.0
 *
 * Cells for the speed-limit experiment:
 *   dco_tapped    ring oscillator with 8 selectable lengths
 *   tf_chain      toggle flip-flop whose feedback goes through K inverters
 *   ripple_count  asynchronous ripple counter with clear
 *
 * As in ring_cells.v, explicitly instantiated cells carry (* keep *), and
 * RTL_SIM selects behavioural models with predicted delays.
 */

`ifdef RTL_SIM
`timescale 1ns / 1ps
`endif
`default_nettype none
/* verilator lint_off UNOPTFLAT */

// ---------------------------------------------------------------------------
// Tapped ring: NAND2 enable + inverter chain, feedback taken after
// 2, 4, 6, 8, 10, 12, 16 or 24 inverters (always an odd number of inversions).
// The output is buffered outside the loop: inv_2 keeps the loop load small,
// clkinv_8 drives the flip-flop clocks (an inv_2 alone could not reach full
// swing at the fastest tap).
module dco_tapped (
    input  wire       en,
    input  wire [2:0] tap,
    output wire       out
);
`ifdef RTL_SIM
  real hp;
  always @* begin
    case (tap)
      3'd0: hp = 0.95;
      3'd1: hp = 1.30;
      3'd2: hp = 1.65;
      3'd3: hp = 2.00;
      3'd4: hp = 2.35;
      3'd5: hp = 2.70;
      3'd6: hp = 3.40;
      default: hp = 4.80;
    endcase
  end
  reg o;
  initial o = 1'b0;
  always begin
    wait (en === 1'b1);
    #(hp) o = ~o;
    if (en !== 1'b1) o = 1'b0;
  end
  assign out = o;
`else
  wire [24:0] n;
  reg fb;
  always @* begin
    case (tap)
      3'd0: fb = n[2];
      3'd1: fb = n[4];
      3'd2: fb = n[6];
      3'd3: fb = n[8];
      3'd4: fb = n[10];
      3'd5: fb = n[12];
      3'd6: fb = n[16];
      default: fb = n[24];
    endcase
  end
  (* keep *) gf180mcu_fd_sc_mcu7t5v0__nand2_1 g0 (.A1(en), .A2(fb), .ZN(n[0]));
  genvar i;
  generate
    for (i = 1; i <= 24; i = i + 1) begin : st
      (* keep *) gf180mcu_fd_sc_mcu7t5v0__inv_1 g (.I(n[i-1]), .ZN(n[i]));
    end
  endgenerate
  wire ob_n;
  (* keep *) gf180mcu_fd_sc_mcu7t5v0__inv_2 ob (.I(n[0]), .ZN(ob_n));
  (* keep *) gf180mcu_fd_sc_mcu7t5v0__clkinv_8 ob2 (.I(ob_n), .ZN(out));
`endif
endmodule

// ---------------------------------------------------------------------------
// Toggle flip-flop with a deliberate feedback path: Q -> K inverters -> XOR(en) -> D.
// It toggles on every clock while en = 1 if the path is faster than the clock
// period, and starts missing toggles once it is not.
module tf_chain #(
    parameter integer K = 0,         // number of inverters (even)
    parameter real    DLY_NS = 0.0   // RTL_SIM only: modelled path delay
) (
    input  wire clk_in,
    input  wire en,
    input  wire clr,
    output reg  q
);
  wire qd;
  wire d;
`ifdef RTL_SIM
  reg qd_r;
  initial qd_r = 1'b0;
  always @(q) qd_r <= #(DLY_NS) q;  // transport delay
  assign qd = qd_r;
  assign d  = qd ^ en;
`else
  generate
    if (K == 0) begin : direct
      assign qd = q;
    end else begin : chain
      wire [K:0] n;
      assign n[0] = q;
      genvar i;
      for (i = 1; i <= K; i = i + 1) begin : st
        (* keep *) gf180mcu_fd_sc_mcu7t5v0__inv_1 g (.I(n[i-1]), .ZN(n[i]));
      end
      assign qd = n[K];
    end
  endgenerate
  (* keep *) gf180mcu_fd_sc_mcu7t5v0__xor2_1 x (.A1(qd), .A2(en), .Z(d));
`endif
  always @(posedge clk_in or posedge clr)
    if (clr) q <= 1'b0;
    else q <= d;
endmodule

// ---------------------------------------------------------------------------
// N-bit ripple counter of rising edges on clk_in, cleared by clr.
module ripple_count #(
    parameter integer N = 16
) (
    input  wire         clk_in,
    input  wire         clr,
    output wire [N-1:0] count
);
  reg b0;
  always @(posedge clk_in or posedge clr)
    if (clr) b0 <= 1'b0;
    else b0 <= ~b0;
  assign count[0] = b0;
  genvar i;
  generate
    for (i = 1; i < N; i = i + 1) begin : st
      reg b;
      always @(negedge count[i-1] or posedge clr)
        if (clr) b <= 1'b0;
        else b <= ~b;
      assign count[i] = b;
    end
  endgenerate
endmodule
