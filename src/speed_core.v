/*
 * Copyright (c) 2026
 * SPDX-License-Identifier: Apache-2.0
 *
 * Speed-limit experiment.
 *
 * A tapped ring oscillator (8 lengths) clocks four toggle flip-flops whose
 * feedback paths go through 0, 16, 32 and 56 inverters. During a gate of 2^G
 * clk cycles the frequency counter counts ring cycles, and each toggle
 * flip-flop's output is counted by its own ripple counter. A flip-flop that
 * keeps up toggles on every ring cycle, so its counter reads ceil(count / 2).
 * Once the ring is faster than the flip-flop's feedback path, it starts
 * missing toggles.
 *
 * Pins
 *   ui[2:0]  ring length (tap) select
 *   ui[3]    enable ring
 *   ui[6:4]  result word: 0 = ring cycles (28 bits), 1..4 = toggle counts
 *            for 0, 16, 32, 56 inverters (16 bits)
 *   ui[7]    start (rising edge)
 *   uio[1:0] in:  result byte select
 *   uio[3:2] in:  gate length 2^10 / 2^14 / 2^18 / 2^22 clk cycles
 *   uio[4]   out: done
 *   uio[5]   out: ring / 256
 *   uio[7]   out: busy
 */

`default_nettype none

module speed_core (
    input  wire [7:0] ui_in,
    output wire [7:0] uo_out,
    input  wire [7:0] uio_in,
    output wire [7:0] uio_out,
    output wire [7:0] uio_oe,
    input  wire       ena,
    input  wire       clk,
    input  wire       rst_n
);

  wire [2:0] tap  = ui_in[2:0];
  wire       en   = rst_n & ui_in[3];
  wire [2:0] wsel = ui_in[6:4];
  wire [1:0] bsel = uio_in[1:0];
  wire [1:0] gsel = uio_in[3:2];

  wire dco;
  dco_tapped osc (.en(en), .tap(tap), .out(dco));

  wire [27:0] count;
  wire done, busy, gate_s, clr;
  freq_counter fc (
      .clk     (clk),
      .rst_n   (rst_n),
      .start   (ui_in[7]),
      .gsel    (gsel),
      .sig     (dco),
      .ext_mode(1'b0),
      .ext_req (),
      .ext_ack (1'b0),
      .count   (count),
      .done    (done),
      .busy    (busy),
      .gate_s  (gate_s),
      .clr_o   (clr)
  );

  wire [3:0] tq;
  wire [15:0] tc0, tc1, tc2, tc3;
  tf_chain #(.K(0),  .DLY_NS(0.00)) t0 (.clk_in(dco), .en(gate_s), .clr(clr), .q(tq[0]));
  tf_chain #(.K(16), .DLY_NS(2.40)) t1 (.clk_in(dco), .en(gate_s), .clr(clr), .q(tq[1]));
  tf_chain #(.K(32), .DLY_NS(4.80)) t2 (.clk_in(dco), .en(gate_s), .clr(clr), .q(tq[2]));
  tf_chain #(.K(56), .DLY_NS(8.40)) t3 (.clk_in(dco), .en(gate_s), .clr(clr), .q(tq[3]));
  ripple_count #(.N(16)) c0 (.clk_in(tq[0]), .clr(clr), .count(tc0));
  ripple_count #(.N(16)) c1 (.clk_in(tq[1]), .clr(clr), .count(tc1));
  ripple_count #(.N(16)) c2 (.clk_in(tq[2]), .clr(clr), .count(tc2));
  ripple_count #(.N(16)) c3 (.clk_in(tq[3]), .clr(clr), .count(tc3));

  wire div;
  ripple_div #(.N(8)) dv (.clk_in(dco), .rst_n(rst_n), .out(div));

  reg [31:0] result;
  always @* begin
    case (wsel)
      3'd0: result = {4'd0, count};
      3'd1: result = {16'd0, tc0};
      3'd2: result = {16'd0, tc1};
      3'd3: result = {16'd0, tc2};
      3'd4: result = {16'd0, tc3};
      default: result = 32'd0;
    endcase
  end

  assign uo_out  = result[8*bsel +: 8];
  assign uio_out = {busy, 1'b0, div, done, 4'b0000};
  assign uio_oe  = 8'b1111_0000;

  wire _unused = &{ena, uio_in[7:4], 1'b0};

endmodule
