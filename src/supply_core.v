/*
 * Copyright (c) 2026
 * SPDX-License-Identifier: Apache-2.0
 *
 * Supply-noise sensor (time-to-digital converter).
 *
 * Every clk cycle an edge is launched into tdc_line and the 64 window taps
 * are captured one interval later. The number of taps the edge reached is
 * the per-cycle code: lower supply -> slower gates -> smaller code. Over a
 * gate of 2^G cycles the core keeps min, max and sum of the codes. When the
 * gate closes, the capture register freezes and becomes a shift register for
 * the last thermometer word (until the next start).
 *
 * Pins
 *   ui[2:0]  coarse prefix: 0..14 dlyb_1 cells in steps of 2
 *   ui[3]    enable
 *   ui[4]    interval: 0 = full clk period (launch on rising edge),
 *                      1 = half period (launch on falling edge)
 *   ui[5]    result word: 0 = {0, last, max, min}, 1 = sum of codes
 *   ui[6]    shift (rising edge): shift the raw snapshot right by one
 *   ui[7]    start (rising edge)
 *   uio[1:0] in:  result byte select
 *   uio[3:2] in:  gate length 2^10 / 2^14 / 2^18 / 2^22 clk cycles
 *   uio[4]   out: done
 *   uio[5]   out: snapshot bit (serial out, tap 0 first; 1 = edge reached tap)
 */
`ifdef RTL_SIM
`timescale 1ns / 1ps
`endif
`default_nettype none

module supply_core (
    input  wire [7:0] ui_in,
    output wire [7:0] uo_out,
    input  wire [7:0] uio_in,
    output wire [7:0] uio_out,
    output wire [7:0] uio_oe,
    input  wire       ena,
    input  wire       clk,
    input  wire       rst_n
);
  wire [2:0] psel  = ui_in[2:0];
  wire       en    = ui_in[3];
  wire       half  = ui_in[4];
  wire       wsel  = ui_in[5];
  wire [1:0] bsel  = uio_in[1:0];
  wire [1:0] gsel  = uio_in[3:2];

  // --- launch ---------------------------------------------------------------
  reg lp, ln;
  always @(posedge clk or negedge rst_n)
    if (!rst_n) lp <= 1'b0;
    else if (en) lp <= ~lp;
  always @(negedge clk or negedge rst_n)
    if (!rst_n) ln <= 1'b0;
    else if (en) ln <= ~ln;
  wire launch = half ? ln : lp;

  wire [63:0] w;
  tdc_line line (.in(launch), .psel(psel), .w(w));

  // --- capture and thermometer decode -------------------------------------------
  // w[i] = launch ^ ((i+1) & 1) once the edge has passed stage i.
  localparam [63:0] POL = 64'h5555_5555_5555_5555;
  reg [63:0] cap;
  reg        lq;
  reg        frozen, par;
  wire       shift_edge;
  always @(posedge clk) begin
    if (!frozen) begin
      cap <= w;
      lq  <= launch;   // value currently travelling down the line
    end else if (shift_edge) begin
      cap <= {1'b0, cap[63:1]};
    end
  end
  // A tap the edge reached reads lq ^ POL; count x = cap ^ POL and fix up
  // with lq once at the end (keeps lq's fan-out off the adder tree).
  wire [63:0] x = cap ^ POL;

  // popcount as an adder tree
  wire [1:0] s1 [0:31];
  wire [2:0] s2 [0:15];
  wire [3:0] s3 [0:7];
  wire [4:0] s4 [0:3];
  wire [5:0] s5 [0:1];
  genvar k;
  generate
    for (k = 0; k < 32; k = k + 1) begin : a1
      assign s1[k] = x[2*k] + x[2*k+1];
    end
    for (k = 0; k < 16; k = k + 1) begin : a2
      assign s2[k] = s1[2*k] + s1[2*k+1];
    end
    for (k = 0; k < 8; k = k + 1) begin : a3
      assign s3[k] = s2[2*k] + s2[2*k+1];
    end
    for (k = 0; k < 4; k = k + 1) begin : a4
      assign s4[k] = s3[2*k] + s3[2*k+1];
    end
    for (k = 0; k < 2; k = k + 1) begin : a5
      assign s5[k] = s4[2*k] + s4[2*k+1];
    end
  endgenerate

  wire [6:0] pc = s5[0] + s5[1];
  reg  [6:0] code;
  reg       en_d, en_dd;
  always @(posedge clk or negedge rst_n)
    if (!rst_n) begin
      code  <= 7'd0;
      en_d  <= 1'b0;
      en_dd <= 1'b0;
    end else begin
      en_d  <= en;
      en_dd <= en_d;
      code  <= en_dd ? (lq ? pc : 7'd64 - pc) : 7'd0;
    end

  // --- measurement window -----------------------------------------------------
  reg [2:0] start_s, shift_s;
  always @(posedge clk or negedge rst_n)
    if (!rst_n) begin
      start_s <= 3'b0;
      shift_s <= 3'b0;
    end else begin
      start_s <= {start_s[1:0], ui_in[7]};
      shift_s <= {shift_s[1:0], ui_in[6]};
    end
  wire start_edge = start_s[1] & ~start_s[2];
  assign shift_edge = shift_s[1] & ~shift_s[2];

  reg        busy, done;
  reg [22:0] t;
  reg [6:0]  cmin, cmax;
  reg [31:0] sum;
  reg [6:0]  last;
  wire t_end = (gsel == 2'd0) ? t[10] :
               (gsel == 2'd1) ? t[14] :
               (gsel == 2'd2) ? t[18] : t[22];
  always @(posedge clk or negedge rst_n)
    if (!rst_n) begin
      busy <= 1'b0;
      done <= 1'b0;
      t    <= 23'd0;
      cmin <= 7'h7F;
      cmax <= 7'd0;
      sum  <= 32'd0;
      last <= 7'd0;
      frozen <= 1'b0;
      par  <= 1'b0;
    end else if (start_edge) begin
      frozen <= 1'b0;
      busy <= 1'b1;
      done <= 1'b0;
      t    <= 23'd0;
      cmin <= 7'h7F;
      cmax <= 7'd0;
      sum  <= 32'd0;
    end else if (busy) begin
      if (code < cmin) cmin <= code;
      if (code > cmax) cmax <= code;
      sum <= sum + {25'd0, code};
      t   <= t + 23'd1;
      if (t_end) begin
        busy   <= 1'b0;
        done   <= 1'b1;
        last   <= code;
        frozen <= 1'b1;
        par    <= 1'b1;     // POL bit of tap 0
      end
    end else if (frozen & shift_edge) begin
      par <= ~par;
    end

  wire sout = frozen & ~(cap[0] ^ par ^ lq);

  // --- readout ---------------------------------------------------------------
  wire [31:0] result = wsel ? sum : {9'd0, last, 1'b0, cmax, 1'b0, cmin};
  assign uo_out  = result[8*bsel +: 8];
  assign uio_out = {busy, 1'b0, sout, done, 4'b0000};
  assign uio_oe  = 8'b1111_0000;

  wire _unused = &{ena, uio_in[7:4], 1'b0};
endmodule
