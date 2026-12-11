/*
 * Copyright (c) 2026
 * SPDX-License-Identifier: Apache-2.0
 *
 * Ring-oscillator temperature sensor experiment (GF180MCU).
 *
 * Four sensor rings with different temperature / supply sensitivities
 *   0: S0  NAND2 + 20 x inv_1   (balanced inverter ring)
 *   1: S1  21 x nand2_1         (stacked NMOS)
 *   2: S2  21 x nor2_1          (stacked PMOS)
 *   3: S3  NAND2 + 8 x dlyb_1   (delay-cell ring)
 * plus an on-chip heater: four short fast rings, each driving an 8-stage divider,
 * switchable in steps (0, 1, 2 or 4 rings on).
 *
 * Pins
 *   ui[1:0]  sensor select
 *   ui[2]    enable the selected sensor
 *   ui[4:3]  heater level: 0 = off, 1 = one ring, 2 = two rings, 3 = four rings
 *   ui[5]    enable all four sensors
 *   ui[6]    unused
 *   ui[7]    start (rising edge)
 *   uio[1:0] in:  result byte select (0 = least significant)
 *   uio[3:2] in:  gate length: 2^10, 2^14, 2^18, 2^22 clk cycles
 *   uio[4]   out: done
 *   uio[5]   out: selected sensor / 256
 *   uio[6]   out: heater activity indicator
 *   uio[7]   out: busy
 *   uo[7:0]  out: selected byte of {4'b0, count[27:0]}
 */
`ifdef RTL_SIM
`timescale 1ns / 1ps
`endif
`default_nettype none

module tempsense_core (
    input  wire [7:0] ui_in,
    output wire [7:0] uo_out,
    input  wire [7:0] uio_in,
    output wire [7:0] uio_out,
    output wire [7:0] uio_oe,
    input  wire       ena,
    input  wire       clk,
    input  wire       rst_n
);
  wire [1:0] ssel   = ui_in[1:0];
  wire       en_sel = ui_in[2];
  wire [1:0] heat   = ui_in[4:3];
  wire       en_all = ui_in[5];
  wire       start  = ui_in[7];
  wire [1:0] bsel   = uio_in[1:0];
  wire [1:0] gsel   = uio_in[3:2];

  // --- sensor rings (all off in reset) ---------------------------------------
  wire [3:0] en;
  genvar k;
  generate
    for (k = 0; k < 4; k = k + 1) begin : ens
      assign en[k] = rst_n & (en_all | (en_sel & (ssel == k)));
    end
  endgenerate

  wire [3:0] s;
  ring_inv21  #(.HALF_NS(3.70))  s0 (.en(en[0]), .out(s[0]));
  ring_nand21 #(.HALF_NS(4.90))  s1 (.en(en[1]), .out(s[1]));
  ring_nor21  #(.HALF_NS(5.50))  s2 (.en(en[2]), .out(s[2]));
  ring_dly8   #(.HALF_NS(10.00)) s3 (.en(en[3]), .out(s[3]));

  wire sig = s[ssel];

  // --- heater -------------------------------------------------------------------
  wire [3:0] hen;
  assign hen[0] = rst_n & (heat != 2'd0);
  assign hen[1] = rst_n & heat[1];
  assign hen[2] = rst_n & (heat == 2'd3);
  assign hen[3] = rst_n & (heat == 2'd3);

  wire [3:0] h, hdiv;
  generate
    for (k = 0; k < 4; k = k + 1) begin : heater
      ring_heat7 #(.HALF_NS(1.3 + 0.03 * k)) r (.en(hen[k]), .out(h[k]));
      ripple_div #(.N(8)) d (.clk_in(h[k]), .rst_n(rst_n), .out(hdiv[k]));
    end
  endgenerate
  wire heat_ind = ^hdiv;

  // --- frequency counter -----------------------------------------------------
  wire [27:0] count;
  wire        done, busy, ext_req_unused;
  freq_counter fc (
      .clk(clk), .rst_n(rst_n), .start(start), .gsel(gsel), .sig(sig),
      .ext_mode(1'b0), .ext_req(ext_req_unused), .ext_ack(1'b0),
      .count(count), .done(done), .busy(busy)
  );

  // --- scope output: selected sensor / 256 ---------------------------------------
  wire div_s;
  ripple_div #(.N(8)) dv (.clk_in(sig), .rst_n(rst_n), .out(div_s));

  // --- readout -------------------------------------------------------------------
  wire [31:0] result = {4'd0, count};
  assign uo_out = (bsel == 2'd0) ? result[7:0]   :
                  (bsel == 2'd1) ? result[15:8]  :
                  (bsel == 2'd2) ? result[23:16] : result[31:24];

  assign uio_out = {busy, heat_ind, div_s, done, 4'b0000};
  assign uio_oe  = 8'b1111_0000;

  wire _unused = &{ena, ui_in[6], uio_in[7:4], ext_req_unused, 1'b0};
endmodule
