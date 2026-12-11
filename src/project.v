/*
 * Copyright (c) 2026
 * SPDX-License-Identifier: Apache-2.0
 *
 * Ring-oscillator lab (GF180MCU, 1x2 tile)
 *
 * Three experiments on one die region, chosen with uio[7:6]:
 *   00  oscillator experiment (quadosc_core): four rings, frequency and
 *       beat-frequency (jitter) modes
 *   10  temperature experiment (tempsense_core): four sensor rings and an
 *       on-chip heater
 *   01  speed-limit experiment (speed_core): tunable ring clocking toggle
 *       flip-flops with 0/4/8/16-inverter feedback paths
 *   11  supply experiment (supply_core): delay-line supply-noise sensor
 *
 * Only the selected core sees ui_in; the other cores' inputs are held at 0,
 * so its rings stay off. The heater level is the exception: it is latched
 * while the temperature experiment is selected and keeps running after
 * switching to another experiment. That lets you heat the die and watch the
 * oscillators and flip-flop speed limits respond.
 *
 * Pins (see each core for the meaning of ui_in)
 *   ui[7:0]  inputs of the selected core
 *   uio[1:0] in:  result byte select
 *   uio[3:2] in:  gate length 2^10 / 2^14 / 2^18 / 2^22 clk cycles
 *   uio[4]   out: done
 *   uio[5]   out: selected ring / 256
 *   uio[7:6] in:  experiment select
 *   uo[7:0]  out: selected result byte
 */

`default_nettype none

module tt_um_ephemeridis_ringlab (
    input  wire [7:0] ui_in,
    output wire [7:0] uo_out,
    input  wire [7:0] uio_in,
    output wire [7:0] uio_out,
    output wire [7:0] uio_oe,
    input  wire       ena,
    input  wire       clk,
    input  wire       rst_n
);

  wire sel_osc   = (uio_in[7:6] == 2'b00);
  wire sel_temp  = (uio_in[7:6] == 2'b10);
  wire sel_speed = (uio_in[7:6] == 2'b01);
  wire sel_sup   = (uio_in[7:6] == 2'b11);

  // Heater level persists outside the temperature experiment
  reg [1:0] heat_hold;
  always @(posedge clk or negedge rst_n) begin
    if (!rst_n) heat_hold <= 2'b00;
    else if (sel_temp) heat_hold <= ui_in[4:3];
  end

  wire [7:0] qo_ui = sel_osc ? ui_in : 8'h00;
  wire [7:0] sp_ui = sel_speed ? ui_in : 8'h00;
  wire [7:0] su_ui = sel_sup ? ui_in : 8'h00;
  wire [7:0] ts_ui = sel_temp ? ui_in : {3'b000, heat_hold, 3'b000};
  wire [7:0] core_uio_in = {4'b0000, uio_in[3:0]};

  wire [7:0] qo_uo, qo_uio_out, qo_uio_oe;
  wire [7:0] ts_uo, ts_uio_out, ts_uio_oe;
  wire [7:0] sp_uo, sp_uio_out, sp_uio_oe;
  wire [7:0] su_uo, su_uio_out, su_uio_oe;

  quadosc_core osc (
      .ui_in  (qo_ui),
      .uo_out (qo_uo),
      .uio_in (core_uio_in),
      .uio_out(qo_uio_out),
      .uio_oe (qo_uio_oe),
      .ena    (ena),
      .clk    (clk),
      .rst_n  (rst_n)
  );

  tempsense_core temp (
      .ui_in  (ts_ui),
      .uo_out (ts_uo),
      .uio_in (core_uio_in),
      .uio_out(ts_uio_out),
      .uio_oe (ts_uio_oe),
      .ena    (ena),
      .clk    (clk),
      .rst_n  (rst_n)
  );

  speed_core speed (
      .ui_in  (sp_ui),
      .uo_out (sp_uo),
      .uio_in (core_uio_in),
      .uio_out(sp_uio_out),
      .uio_oe (sp_uio_oe),
      .ena    (ena),
      .clk    (clk),
      .rst_n  (rst_n)
  );

  supply_core sup (
      .ui_in  (su_ui),
      .uo_out (su_uo),
      .uio_in (core_uio_in),
      .uio_out(su_uio_out),
      .uio_oe (su_uio_oe),
      .ena    (ena),
      .clk    (clk),
      .rst_n  (rst_n)
  );

  assign uo_out = sel_sup   ? su_uo :
                  sel_temp  ? ts_uo :
                  sel_speed ? sp_uo :
                  sel_osc   ? qo_uo : 8'h00;
  wire [1:0] st = sel_sup   ? su_uio_out[5:4] :
                  sel_temp  ? ts_uio_out[5:4] :
                  sel_speed ? sp_uio_out[5:4] :
                  sel_osc   ? qo_uio_out[5:4] : 2'b00;
  assign uio_out = {2'b00, st, 4'b0000};
  assign uio_oe  = 8'b0011_0000;

  wire _unused = &{qo_uio_oe, ts_uio_oe, sp_uio_oe, su_uio_oe, su_uio_out[7:6], su_uio_out[3:0], qo_uio_out[7:6], ts_uio_out[7:6],
                   sp_uio_out[7:6], qo_uio_out[3:0], ts_uio_out[3:0], sp_uio_out[3:0],
                   uio_in[5:4], 1'b0};

endmodule
