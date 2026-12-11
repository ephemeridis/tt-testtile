/*
 * Copyright (c) 2026
 * SPDX-License-Identifier: Apache-2.0
 *
 * Ring-oscillator characterisation: two designs, four copies each, so the
 * jitter of each ring can be separated without a reference (N-cornered hat,
 * 6 pairs per type).
 *   type 0: A0..A3  NAND2 + 20 x inv_1
 *   type 1: B0..B3  21 x nand2_1
 *
 * Modes
 *   freq (ui[6] = 0): count cycles of ring X over a gate of 2^G clk cycles
 *   beat (ui[6] = 1): sample ring X on ring Y; report one beat period (in Y cycles)
 *
 * Pins
 *   ui[1:0]  X index (counted / sampled ring)
 *   ui[3:2]  Y index (sampling ring, beat mode); X = Y runs all four rings of the type
 *   ui[4]    ring type
 *   ui[5]    enable
 *   ui[6]    mode: 0 = frequency, 1 = beat
 *   ui[7]    start (rising edge)
 *   uio[1:0] in:  result byte select (0 = least significant)
 *   uio[3:2] in:  gate length: 2^10, 2^14, 2^18, 2^22 clk cycles
 *   uio[4]   out: done
 *   uio[5]   out: ring X / 256
 *   uio[6]   out: filtered beat (beat mode)
 *   uio[7]   out: busy
 *   uo[7:0]  out: selected result byte
 *             freq: {4'b0, count[27:0]}
 *             beat: {17'b0, overflow, period[13:0]}
 */
`ifdef RTL_SIM
`timescale 1ns / 1ps
`endif
`default_nettype none

module quadosc_core (
    input  wire [7:0] ui_in,
    output wire [7:0] uo_out,
    input  wire [7:0] uio_in,
    output wire [7:0] uio_out,
    output wire [7:0] uio_oe,
    input  wire       ena,
    input  wire       clk,
    input  wire       rst_n
);
  wire [1:0] xsel  = ui_in[1:0];
  wire [1:0] ysel  = ui_in[3:2];
  wire       rtype = ui_in[4];
  wire       en_on = ui_in[5];
  wire       mode_beat = ui_in[6];
  wire       start = ui_in[7];
  wire [1:0] bsel = uio_in[1:0];
  wire [1:0] gsel = uio_in[3:2];

  // --- ring enables (all off in reset) ---------------------------------------
  wire [3:0] pick;
  genvar k;
  generate
    for (k = 0; k < 4; k = k + 1) begin : ens
      assign pick[k] = rst_n & en_on & ((xsel == k) | (ysel == k) | (xsel == ysel));
    end
  endgenerate
  wire [3:0] en_a = rtype ? 4'b0000 : pick;
  wire [3:0] en_b = rtype ? pick : 4'b0000;

  // --- the eight rings ---------------------------------------------------------
  wire [3:0] ra, rb;
  ring_inv21  #(.HALF_NS(3.70)) ro_a0 (.en(en_a[0]), .out(ra[0]));
  ring_inv21  #(.HALF_NS(3.72)) ro_a1 (.en(en_a[1]), .out(ra[1]));
  ring_inv21  #(.HALF_NS(3.74)) ro_a2 (.en(en_a[2]), .out(ra[2]));
  ring_inv21  #(.HALF_NS(3.76)) ro_a3 (.en(en_a[3]), .out(ra[3]));
  ring_nand21 #(.HALF_NS(4.90)) ro_b0 (.en(en_b[0]), .out(rb[0]));
  ring_nand21 #(.HALF_NS(4.95)) ro_b1 (.en(en_b[1]), .out(rb[1]));
  ring_nand21 #(.HALF_NS(5.00)) ro_b2 (.en(en_b[2]), .out(rb[2]));
  ring_nand21 #(.HALF_NS(5.05)) ro_b3 (.en(en_b[3]), .out(rb[3]));

  wire [3:0] ro = rtype ? rb : ra;
  wire sig_x = ro[xsel];
  wire sig_y = ro[ysel];

  // --- beat meter (Y samples X) ------------------------------------------------
  wire        ext_req, ext_ack, snap_ovf, beat;
  wire [13:0] snap;
  beat_meter bm (
      .sclk(sig_y), .dsig(sig_x), .rst_n(rst_n),
      .req(ext_req), .ack(ext_ack), .snap(snap), .snap_ovf(snap_ovf), .beat(beat)
  );

  // --- frequency counter / measurement sequencer -------------------------------
  wire [27:0] count;
  wire        done, busy;
  freq_counter fc (
      .clk(clk), .rst_n(rst_n), .start(start), .gsel(gsel), .sig(sig_x),
      .ext_mode(mode_beat), .ext_req(ext_req), .ext_ack(ext_ack),
      .count(count), .done(done), .busy(busy)
  );

  // --- scope output: ring X / 256 ------------------------------------------------
  wire div_x;
  ripple_div #(.N(8)) dv (.clk_in(sig_x), .rst_n(rst_n), .out(div_x));

  // --- readout -------------------------------------------------------------------
  wire [31:0] result = mode_beat ? {17'd0, snap_ovf, snap} : {4'd0, count};
  assign uo_out = (bsel == 2'd0) ? result[7:0]   :
                  (bsel == 2'd1) ? result[15:8]  :
                  (bsel == 2'd2) ? result[23:16] : result[31:24];

  assign uio_out = {busy, beat, div_x, done, 4'b0000};
  assign uio_oe  = 8'b1111_0000;

  wire _unused = &{ena, uio_in[7:4], 1'b0};
endmodule
