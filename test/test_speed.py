# SPDX-FileCopyrightText: © 2026
# SPDX-License-Identifier: Apache-2.0
#
# Speed-limit experiment (uio[7:6] = 01).
# RTL models: tapped ring half-periods per tap (ns) and toggle flip-flop
# feedback delays of 0, 2.40, 4.80 and 8.40 ns (transport). Real flip-flops
# add clock-to-Q and setup time, so silicon fails at lower frequencies.

import os

import cocotb
from cocotb.clock import Clock
from cocotb.triggers import ClockCycles, Timer

GL = os.environ.get("GATES") == "yes"
SEL = 0x40  # uio[7:6] = 01: speed-limit experiment
CLK_NS = 20
TAP_HALF_NS = [1.13, 2.02, 2.25, 2.29, 2.60, 3.16, 3.50, 3.97]  # tt SPICE
TF_DLY_NS = [0.00, 2.40, 4.80, 8.40]


def ui(tap=0, en=0, wsel=0, start=0):
    return (tap & 7) | (en << 3) | ((wsel & 7) << 4) | (start << 7)


async def reset(dut):
    clock = Clock(dut.clk, CLK_NS, unit="ns")
    cocotb.start_soon(clock.start())
    dut.ena.value = 1
    dut.ui_in.value = 0
    dut.uio_in.value = SEL
    dut.rst_n.value = 0
    await ClockCycles(dut.clk, 10)
    dut.rst_n.value = 1
    await ClockCycles(dut.clk, 5)


def done(dut):
    return (int(dut.uio_out.value) >> 4) & 1


async def read_word(dut, cfg, gsel, wsel):
    dut.ui_in.value = (cfg & ~0x70) | ((wsel & 7) << 4)
    val = 0
    for b in range(4):
        dut.uio_in.value = SEL | (gsel << 2) | b
        await Timer(1, unit="ns")
        val |= int(dut.uo_out.value) << (8 * b)
    return val


async def run(dut, cfg, gsel=0, timeout_cycles=20000):
    """Start a measurement and return [ring cycles, tf0..tf3 counts]."""
    dut.uio_in.value = SEL | (gsel << 2)
    dut.ui_in.value = cfg
    await ClockCycles(dut.clk, 4)
    dut.ui_in.value = cfg | 0x80
    await ClockCycles(dut.clk, 4)
    dut.ui_in.value = cfg
    for _ in range(timeout_cycles):
        await ClockCycles(dut.clk, 1)
        if done(dut):
            return [await read_word(dut, cfg, gsel, w) for w in range(5)]
    raise AssertionError("measurement timed out")


@cocotb.test()
async def test_speed_reset_and_idle(dut):
    await reset(dut)
    assert int(dut.uio_oe.value) == 0x30
    assert done(dut) == 0
    words = await run(dut, ui(tap=0, en=0))
    assert words == [0, 0, 0, 0, 0], f"ring off should read zero: {words}"


@cocotb.test(skip=GL)
async def test_ring_taps(dut):
    await reset(dut)
    gate_ns = (1 << 10) * CLK_NS
    for tap in range(8):
        words = await run(dut, ui(tap=tap, en=1))
        exp = gate_ns / (2 * TAP_HALF_NS[tap])
        dut._log.info(f"tap {tap}: {words[0]} cycles (expected {exp:.1f})")
        assert abs(words[0] - exp) <= 2, f"tap {tap}: {words[0]} vs {exp:.1f}"


@cocotb.test(skip=GL)
async def test_flipflops_pass_and_fail(dut):
    await reset(dut)
    for tap in [7, 2, 0]:
        period = 2 * TAP_HALF_NS[tap]
        cyc, *tf = await run(dut, ui(tap=tap, en=1))
        exp = (cyc + 1) // 2
        dut._log.info(f"tap {tap} (T={period:.2f} ns): cycles {cyc}, toggles/2 {tf}, expected {exp}")
        for k in range(4):
            if TF_DLY_NS[k] < period:
                assert abs(tf[k] - exp) <= 1, f"tap {tap} tf{k} should keep up: {tf[k]} vs {exp}"
            else:
                assert tf[k] < 0.9 * exp, f"tap {tap} tf{k} should fail: {tf[k]} vs {exp}"


@cocotb.test(skip=GL)
async def test_other_experiments_off(dut):
    """Selecting the speed experiment must keep the oscillator and temperature rings off."""
    await reset(dut)
    dut.ui_in.value = 0xFF & ~0x80   # every ui bit except start
    await ClockCycles(dut.clk, 20)
    assert int(dut.user_project.qo_ui.value) == 0
    assert int(dut.user_project.ts_ui.value) == 0
