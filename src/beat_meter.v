/*
 * Copyright (c) 2026
 * SPDX-License-Identifier: Apache-2.0
 *
 * Beat-period meter. Oscillator `dsig` is sampled on every rising edge of
 * oscillator `sclk`. When the two run at slightly different frequencies the
 * sampled bit forms a slow beat; this module counts sclk cycles between rising
 * edges of the (hysteresis-filtered) beat. The spread of that count measures the
 * relative jitter of the two oscillators.
 *
 * Snapshot handshake: when `req` (asynchronous) differs from `ack`, the next
 * completed beat period (in sclk cycles) is stored in `snap` and `ack` is set equal to `req`.
 * If no beat edge arrives within 16383 sclk cycles, `snap` = 16383 and
 * `snap_ovf` = 1 (the pair is locked, identical, or too close in frequency).
 */
`ifdef RTL_SIM
`timescale 1ns / 1ps
`endif
`default_nettype none

module beat_meter (
    input  wire        sclk,
    input  wire        dsig,
    input  wire        rst_n,
    input  wire        req,
    output reg         ack,
    output reg  [13:0] snap,
    output reg         snap_ovf,
    output reg         beat
);
  // sampling flop followed by two resolution stages
  reg [2:0] smp;
  always @(posedge sclk or negedge rst_n)
    if (!rst_n) smp <= 3'b0;
    else smp <= {smp[1:0], dsig};

  // hysteresis: change state only when two consecutive resolved samples agree
  always @(posedge sclk or negedge rst_n)
    if (!rst_n) beat <= 1'b0;
    else if (smp[2] & smp[1]) beat <= 1'b1;
    else if (~smp[2] & ~smp[1]) beat <= 1'b0;

  reg beat_d;
  always @(posedge sclk or negedge rst_n)
    if (!rst_n) beat_d <= 1'b0;
    else beat_d <= beat;
  wire rise = beat & ~beat_d;

  reg [1:0] req_s;
  always @(posedge sclk or negedge rst_n)
    if (!rst_n) req_s <= 2'b0;
    else req_s <= {req_s[0], req};

  reg [13:0] pcnt;
  wire       pmax = &pcnt;
  always @(posedge sclk or negedge rst_n) begin
    if (!rst_n) begin
      pcnt     <= 14'd0;
      ack      <= 1'b0;
      snap     <= 14'd0;
      snap_ovf <= 1'b0;
    end else if (rise | pmax) begin
      if (req_s[1] != ack) begin
        snap     <= pcnt;
        snap_ovf <= ~rise;
        ack      <= req_s[1];
      end
      pcnt <= 14'd1;   // so snap = whole beat period in sclk cycles
    end else begin
      pcnt <= pcnt + 14'd1;
    end
  end
endmodule
