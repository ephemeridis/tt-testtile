/*
 * Copyright (c) 2026
 * SPDX-License-Identifier: Apache-2.0
 *
 * Gated frequency counter.
 *   - A rising edge on `start` (synchronised to clk) clears the counter, opens the
 *     gate for 2^G cycles of clk (G = 10, 14, 18 or 22, chosen by gsel), closes it,
 *     waits for the ripple counter to settle, then raises `done`.
 *   - The signal under test clocks a 28-bit ripple counter, so only its first stage
 *     has to run at the oscillator frequency.
 *   - `count` is only valid while done = 1.
 *   - In external mode (ext_mode = 1) the start edge instead toggles `ext_req`, and
 *     `done` rises once `ext_ack` (from another clock domain) matches it.
 */
`ifdef RTL_SIM
`timescale 1ns / 1ps
`endif
`default_nettype none

module freq_counter (
    input  wire        clk,
    input  wire        rst_n,
    input  wire        start,     // asynchronous, rising edge starts a measurement
    input  wire [1:0]  gsel,      // gate = 2^10, 2^14, 2^18, 2^22 clk cycles
    input  wire        sig,       // signal under test
    input  wire        ext_mode,  // 1: handshake with an external measurement instead
    output reg         ext_req,
    input  wire        ext_ack,   // asynchronous
    output wire [27:0] count,
    output reg         done,
    output wire        busy,
    output wire        gate_s,    // gate as seen in the sig domain
    output wire        clr_o      // counter clear (for counters added outside)
);
  // --- start synchroniser and edge detect -----------------------------------
  reg [2:0] start_s;
  always @(posedge clk or negedge rst_n)
    if (!rst_n) start_s <= 3'b0;
    else start_s <= {start_s[1:0], start};
  wire start_edge = start_s[1] & ~start_s[2];

  reg [1:0] ack_s;
  always @(posedge clk or negedge rst_n)
    if (!rst_n) ack_s <= 2'b0;
    else ack_s <= {ack_s[0], ext_ack};

  // --- control FSM ------------------------------------------------------------
  localparam S_IDLE = 3'd0, S_CLR = 3'd1, S_GATE = 3'd2, S_SETTLE = 3'd3, S_EXT = 3'd4;
  reg [2:0]  state;
  reg [22:0] t;
  reg        clr;
  reg        gate;

  wire t_end = (gsel == 2'd0) ? t[10] :
               (gsel == 2'd1) ? t[14] :
               (gsel == 2'd2) ? t[18] : t[22];

  always @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      state   <= S_IDLE;
      t       <= 23'd0;
      clr     <= 1'b1;
      gate    <= 1'b0;
      done    <= 1'b0;
      ext_req <= 1'b0;
    end else begin
      case (state)
        S_IDLE: begin
          clr <= 1'b0;
          if (start_edge) begin
            done <= 1'b0;
            if (ext_mode) begin
              ext_req <= ~ext_req;
              state   <= S_EXT;
            end else begin
              clr   <= 1'b1;
              t     <= 23'd0;
              state <= S_CLR;
            end
          end
        end
        S_CLR: begin             // hold clear for 4 clk cycles
          t <= t + 23'd1;
          if (t[2]) begin
            clr   <= 1'b0;
            t     <= 23'd1;      // gate stays high for exactly 2^G clk cycles
            gate  <= 1'b1;
            state <= S_GATE;
          end
        end
        S_GATE: begin
          if (t_end) begin
            gate  <= 1'b0;
            t     <= 23'd0;
            state <= S_SETTLE;
          end else t <= t + 23'd1;
        end
        S_SETTLE: begin          // let the gate sync and the ripple chain settle
          t <= t + 23'd1;
          if (t[5]) begin
            done  <= 1'b1;
            state <= S_IDLE;
          end
        end
        S_EXT: begin
          if (ack_s[1] == ext_req) begin
            done  <= 1'b1;
            state <= S_IDLE;
          end
        end
        default: state <= S_IDLE;
      endcase
    end
  end

  assign busy = (state != S_IDLE);

  // --- gate synchronised into the oscillator domain ---------------------------
  reg [1:0] en_s;
  always @(posedge sig or posedge clr)
    if (clr) en_s <= 2'b0;
    else en_s <= {en_s[0], gate};

  // --- 28-bit ripple counter --------------------------------------------------
  wire [27:0] c;
  reg b0;
  always @(posedge sig or posedge clr)
    if (clr) b0 <= 1'b0;
    else if (en_s[1]) b0 <= ~b0;
  assign c[0] = b0;

  genvar i;
  generate
    for (i = 1; i < 28; i = i + 1) begin : rip
      reg b;
      always @(negedge c[i-1] or posedge clr)
        if (clr) b <= 1'b0;
        else b <= ~b;
      assign c[i] = b;
    end
  endgenerate

  assign count  = c[27:0];
  assign gate_s = en_s[1];
  assign clr_o  = clr;
endmodule
