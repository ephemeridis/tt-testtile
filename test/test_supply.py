# SPDX-FileCopyrightText: © 2026
# SPDX-License-Identifier: Apache-2.0
#
# Supply experiment (uio[7:6] = 11). RTL model: 0.12 ns per window stage,
# 1.3 ns per dlyb, so code = floor((interval - 2.6 * psel) / 0.12), 0..64.

import math
import os

import cocotb
from cocotb.clock import Clock
from cocotb.triggers import ClockCycles, Timer

GL = os.environ.get("GATES") == "yes"
SEL = 0xC0
STAGE, DLY = 0.12, 1.30


def ui(psel=0, en=0, half=0, wsel=0, shift=0, start=0):
    return psel | (en << 3) | (half << 4) | (wsel << 5) | (shift << 6) | (start << 7)


def expected(interval, psel):
    return max(0, min(64, math.floor((interval - 2 * DLY * psel) / STAGE)))


async def reset(dut, period_ns=20):
    cocotb.start_soon(Clock(dut.clk, period_ns, unit="ns").start())
    dut.ena.value = 1
    dut.ui_in.value = 0
    dut.uio_in.value = SEL
    dut.rst_n.value = 0
    await ClockCycles(dut.clk, 10)
    dut.rst_n.value = 1
    await ClockCycles(dut.clk, 5)


def done(dut):
    return (int(dut.uio_out.value) >> 4) & 1


async def read_word(dut, cfg, wsel):
    dut.ui_in.value = cfg | (wsel << 5)
    val = 0
    for b in range(4):
        dut.uio_in.value = SEL | b
        await Timer(1, unit="ns")
        val |= int(dut.uo_out.value) << (8 * b)
    return val


async def measure(dut, cfg):
    dut.uio_in.value = SEL
    dut.ui_in.value = cfg
    await ClockCycles(dut.clk, 8)
    dut.ui_in.value = cfg | 0x80
    await ClockCycles(dut.clk, 4)
    dut.ui_in.value = cfg
    for _ in range(5000):
        await ClockCycles(dut.clk, 1)
        if done(dut):
            w0 = await read_word(dut, cfg, 0)
            w1 = await read_word(dut, cfg, 1)
            return w0 & 0x7F, (w0 >> 8) & 0x7F, (w0 >> 16) & 0x7F, w1
    raise AssertionError("measurement timed out")


async def check(dut, period, psel, half):
    await reset(dut, period)
    interval = period / 2 if half else period
    k = expected(interval, psel)
    cmin, cmax, last, total = await measure(dut, ui(psel=psel, en=1, half=half))
    dut._log.info(f"T={period} half={half} psel={psel}: min {cmin} max {cmax} last {last} "
                  f"sum {total}, expected {k}")
    assert cmin == cmax == last == k, f"codes {cmin}/{cmax}/{last}, expected {k}"
    assert total == k * 1025, f"sum {total}, expected {k * 1025}"


@cocotb.test()
async def test_supply_reset_and_idle(dut):
    await reset(dut)
    assert int(dut.uio_oe.value) == 0x30
    assert done(dut) == 0
    assert int(dut.uo_out.value) == 0x7F       # min starts at 127
    assert (int(dut.uio_out.value) >> 5) & 1 == 0


@cocotb.test(skip=GL)
async def test_full_period(dut):
    await check(dut, 20, 6, 0)


@cocotb.test(skip=GL)
async def test_longer_period_moves_code(dut):
    await check(dut, 21.5, 6, 0)


@cocotb.test(skip=GL)
async def test_prefix_select(dut):
    await check(dut, 22, 7, 0)


@cocotb.test(skip=GL)
async def test_half_period(dut):
    await check(dut, 20, 3, 1)


@cocotb.test(skip=GL)
async def test_disabled_reads_zero(dut):
    await reset(dut)
    cmin, cmax, last, total = await measure(dut, ui(psel=6, en=0))
    assert (cmin, cmax, last, total) == (0, 0, 0, 0)


@cocotb.test(skip=GL)
async def test_serial_snapshot(dut):
    await reset(dut, 20)
    cfg = ui(psel=6, en=1)
    k = expected(20, 6)
    await measure(dut, cfg)
    bits = []
    for _ in range(64):
        bits.append((int(dut.uio_out.value) >> 5) & 1)
        dut.ui_in.value = cfg | 0x40
        await ClockCycles(dut.clk, 4)
        dut.ui_in.value = cfg
        await ClockCycles(dut.clk, 4)
    assert bits == [1] * k + [0] * (64 - k), f"snapshot {''.join(map(str, bits))}"


@cocotb.test(skip=GL)
async def test_heater_runs_during_supply(dut):
    """Heater latched in the temperature experiment keeps running here (aggressor)."""
    await reset(dut)
    dut.uio_in.value = 0x80
    dut.ui_in.value = 3 << 3
    await ClockCycles(dut.clk, 4)
    dut.uio_in.value = SEL
    dut.ui_in.value = ui(psel=6, en=1)
    await ClockCycles(dut.clk, 4)
    assert int(dut.user_project.heat_hold.value) == 3
    assert int(dut.user_project.su_ui.value) == ui(psel=6, en=1)
