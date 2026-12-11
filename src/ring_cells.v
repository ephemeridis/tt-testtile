/*
 * Copyright (c) 2026
 * SPDX-License-Identifier: Apache-2.0
 *
 * Ring oscillators built from explicitly instantiated GF180MCU standard cells.
 * Every ring is gated by an enable: with en = 0 the loop is held static, so the
 * rings never oscillate unless the user turns them on (this also keeps gate-level
 * simulation from hanging).
 *
 * In RTL simulation (define RTL_SIM) each ring is replaced by a behavioural model
 * with a fixed half-period, so the counters around it can be tested.
 */
`ifdef RTL_SIM
`timescale 1ns / 1ps
`endif
`default_nettype none

/* verilator lint_off UNOPTFLAT */

// ---------------------------------------------------------------------------
// Behavioural ring used only in RTL simulation
// ---------------------------------------------------------------------------
`ifdef RTL_SIM
module ring_model #(
    parameter real HALF_NS = 3.7
) (
    input  wire en,
    output reg  out
);
  initial out = 1'b0;
  always begin
    wait (en === 1'b1);
    #(HALF_NS) out = ~out;
    if (en !== 1'b1) out = 1'b0;
  end
endmodule
`endif

// ---------------------------------------------------------------------------
// NAND2 enable + 20 x inv_1  (21 inversions)
// ---------------------------------------------------------------------------
module ring_inv21 #(
    parameter real HALF_NS = 3.7
) (
    input  wire en,
    output wire out
);
`ifdef RTL_SIM
  ring_model #(.HALF_NS(HALF_NS)) m (.en(en), .out(out));
`else
  (* keep *) wire [20:0] n;
  (* keep *) gf180mcu_fd_sc_mcu7t5v0__nand2_1 g0 (.A1(en), .A2(n[20]), .ZN(n[0]));
  genvar i;
  generate
    for (i = 1; i <= 20; i = i + 1) begin : st
      (* keep *) gf180mcu_fd_sc_mcu7t5v0__inv_1 g (.I(n[i-1]), .ZN(n[i]));
    end
  endgenerate
  assign out = n[20];
`endif
endmodule

// ---------------------------------------------------------------------------
// 21 x nand2_1, every stage gated by en (stacked NMOS pull-down)
// ---------------------------------------------------------------------------
module ring_nand21 #(
    parameter real HALF_NS = 4.9
) (
    input  wire en,
    output wire out
);
`ifdef RTL_SIM
  ring_model #(.HALF_NS(HALF_NS)) m (.en(en), .out(out));
`else
  (* keep *) wire [20:0] n;
  genvar i;
  generate
    for (i = 0; i <= 20; i = i + 1) begin : st
      if (i == 0) begin : first
        (* keep *) gf180mcu_fd_sc_mcu7t5v0__nand2_1 g (.A1(en), .A2(n[20]), .ZN(n[0]));
      end else begin : rest
        (* keep *) gf180mcu_fd_sc_mcu7t5v0__nand2_1 g (.A1(en), .A2(n[i-1]), .ZN(n[i]));
      end
    end
  endgenerate
  assign out = n[20];
`endif
endmodule

// ---------------------------------------------------------------------------
// 21 x nor2_1, every stage gated by en_n (stacked PMOS pull-up)
// ---------------------------------------------------------------------------
module ring_nor21 #(
    parameter real HALF_NS = 5.5
) (
    input  wire en,
    output wire out
);
`ifdef RTL_SIM
  ring_model #(.HALF_NS(HALF_NS)) m (.en(en), .out(out));
`else
  wire en_n = ~en;
  (* keep *) wire [20:0] n;
  genvar i;
  generate
    for (i = 0; i <= 20; i = i + 1) begin : st
      if (i == 0) begin : first
        (* keep *) gf180mcu_fd_sc_mcu7t5v0__nor2_1 g (.A1(en_n), .A2(n[20]), .ZN(n[0]));
      end else begin : rest
        (* keep *) gf180mcu_fd_sc_mcu7t5v0__nor2_1 g (.A1(en_n), .A2(n[i-1]), .ZN(n[i]));
      end
    end
  endgenerate
  assign out = n[20];
`endif
endmodule

// ---------------------------------------------------------------------------
// NAND2 enable + 8 x dlyb_1 delay cells (1 inversion; delay-cell dominated)
// ---------------------------------------------------------------------------
module ring_dly8 #(
    parameter real HALF_NS = 10.0
) (
    input  wire en,
    output wire out
);
`ifdef RTL_SIM
  ring_model #(.HALF_NS(HALF_NS)) m (.en(en), .out(out));
`else
  (* keep *) wire [8:0] n;
  (* keep *) gf180mcu_fd_sc_mcu7t5v0__nand2_1 g0 (.A1(en), .A2(n[8]), .ZN(n[0]));
  genvar i;
  generate
    for (i = 1; i <= 8; i = i + 1) begin : st
      (* keep *) gf180mcu_fd_sc_mcu7t5v0__dlyb_1 g (.I(n[i-1]), .Z(n[i]));
    end
  endgenerate
  assign out = n[8];
`endif
endmodule

// ---------------------------------------------------------------------------
// Short, fast ring used as a heater: NAND2 enable + 6 x inv_1 (7 inversions)
// ---------------------------------------------------------------------------
module ring_heat7 #(
    parameter real HALF_NS = 1.3
) (
    input  wire en,
    output wire out
);
`ifdef RTL_SIM
  ring_model #(.HALF_NS(HALF_NS)) m (.en(en), .out(out));
`else
  (* keep *) wire [6:0] n;
  (* keep *) gf180mcu_fd_sc_mcu7t5v0__nand2_1 g0 (.A1(en), .A2(n[6]), .ZN(n[0]));
  genvar i;
  generate
    for (i = 1; i <= 6; i = i + 1) begin : st
      (* keep *) gf180mcu_fd_sc_mcu7t5v0__inv_1 g (.I(n[i-1]), .ZN(n[i]));
    end
  endgenerate
  assign out = n[6];
`endif
endmodule

// ---------------------------------------------------------------------------
// Asynchronous ripple divider: out toggles once every 2^(N-1) input cycles
// ---------------------------------------------------------------------------
module ripple_div #(
    parameter N = 8
) (
    input  wire clk_in,
    input  wire rst_n,
    output wire out
);
  wire [N:0] c;
  assign c[0] = clk_in;
  genvar i;
  generate
    for (i = 0; i < N; i = i + 1) begin : st
      reg b;
      if (i == 0) begin : first
        always @(posedge c[0] or negedge rst_n)
          if (!rst_n) b <= 1'b0;
          else b <= ~b;
      end else begin : rest
        always @(negedge c[i] or negedge rst_n)
          if (!rst_n) b <= 1'b0;
          else b <= ~b;
      end
      assign c[i+1] = b;
    end
  endgenerate
  assign out = c[N];
endmodule

/* verilator lint_on UNOPTFLAT */
