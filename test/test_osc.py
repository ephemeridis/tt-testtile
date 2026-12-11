# SPDX-FileCopyrightText: © 2026
# SPDX-License-Identifier: Apache-2.0
#
# RTL tests use behavioural ring models (RTL_SIM) with known half-periods:
#   A0..A3 3.70/3.72/3.74/3.76 ns, B0..B3 4.90/4.95/5.00/5.05 ns
# Gate-level tests never enable a ring (zero-delay rings would hang the
# simulator); they check reset state and the measurement sequencer only.

import os

import cocotb
from cocotb.clock import Clock
from cocotb.triggers import ClockCycles, Timer

GL = os.environ.get("GATES") == "yes"
SEL = 0x00  # uio[7]: experiment select
CLK_NS = 20
HALF_NS = [[3.70, 3.72, 3.74, 3.76], [4.90, 4.95, 5.00, 5.05]]


def ui(xsel=0, ysel=0, rtype=0, en=0, beat=0, start=0):
    return (xsel & 3) | ((ysel & 3) << 2) | (rtype << 4) | (en << 5) | (beat << 6) | (start << 7)


async def reset(dut):
    clock = Clock(dut.clk, CLK_NS, unit="ns")
    cocotb.start_soon(clock.start())
    dut.ena.value = 1
    dut.ui_in.value = 0
    dut.uio_in.value = SEL | (0)
    dut.rst_n.value = 0
    await ClockCycles(dut.clk, 10)
    dut.rst_n.value = 1
    await ClockCycles(dut.clk, 5)


def done(dut):
    return (int(dut.uio_out.value) >> 4) & 1


async def read_result(dut, gsel):
    val = 0
    for b in range(4):
        dut.uio_in.value = SEL | ((gsel << 2) | b)
        await Timer(1, unit="ns")
        val |= int(dut.uo_out.value) << (8 * b)
    return val


async def measure(dut, cfg, gsel=0, timeout_cycles=20000):
    dut.uio_in.value = SEL | (gsel << 2)
    dut.ui_in.value = cfg
    await ClockCycles(dut.clk, 4)
    dut.ui_in.value = cfg | 0x80
    await ClockCycles(dut.clk, 4)
    dut.ui_in.value = cfg
    for _ in range(timeout_cycles):
        await ClockCycles(dut.clk, 1)
        if done(dut):
            return await read_result(dut, gsel)
    raise AssertionError("measurement timed out")


@cocotb.test()
async def test_reset_and_idle(dut):
    await reset(dut)
    assert int(dut.uio_oe.value) == 0x30
    assert done(dut) == 0
    assert int(dut.uo_out.value) == 0
    # a measurement with every ring off must complete and read zero
    val = await measure(dut, ui(xsel=0, en=0), gsel=0)
    assert val == 0, f"count with ring off = {val}"


@cocotb.test(skip=GL)
async def test_frequency_mode(dut):
    await reset(dut)
    gate_ns = (1 << 10) * CLK_NS
    for t in range(2):
        for r in range(4):
            expected = gate_ns / (2 * HALF_NS[t][r])
            val = await measure(dut, ui(xsel=r, rtype=t, en=1), gsel=0)
            dut._log.info(f"ring {'AB'[t]}{r}: count {val}, expected ~{expected:.1f}")
            assert abs(val - expected) <= 3, f"ring {'AB'[t]}{r}: {val} vs {expected:.1f}"


@cocotb.test(skip=GL)
async def test_beat_mode(dut):
    await reset(dut)
    # A0 sampled by A1: beat period = fY / |fX - fY| in Y cycles
    fx, fy = 1 / (2 * HALF_NS[0][0]), 1 / (2 * HALF_NS[0][1])
    expected = fy / abs(fx - fy)
    # let the rings run so a full beat has passed before the first snapshot
    dut.ui_in.value = ui(xsel=0, ysel=1, en=1, beat=1)
    await Timer(5000, unit="ns")
    seen = []
    for _ in range(3):
        val = await measure(dut, ui(xsel=0, ysel=1, en=1, beat=1))
        period, ovf = val & 0x3FFF, (val >> 14) & 1
        seen.append(period)
        assert ovf == 0, "unexpected overflow"
        assert abs(period - expected) <= 3, f"beat period {period} vs {expected:.1f}"
    dut._log.info(f"beat periods {seen}, expected ~{expected:.1f}")


@cocotb.test(skip=GL)
async def test_beat_overflow(dut):
    await reset(dut)
    # a ring sampled by itself never beats: expect the overflow flag
    val = await measure(dut, ui(xsel=2, ysel=2, rtype=1, en=1, beat=1), timeout_cycles=60000)
    assert (val >> 14) & 1 == 1, f"expected overflow, got {val:#x}"
    assert val & 0x3FFF == 0x3FFF


@cocotb.test(skip=GL)
async def test_scope_divider(dut):
    await reset(dut)
    dut.ui_in.value = ui(xsel=0, en=1)
    # ring X / 256 should toggle every 128 ring periods (~947 ns for A0)
    await Timer(200, unit="ns")
    first = (int(dut.uio_out.value) >> 5) & 1
    toggled = False
    for _ in range(300):
        await Timer(10, unit="ns")
        if ((int(dut.uio_out.value) >> 5) & 1) != first:
            toggled = True
            break
    assert toggled, "scope divider output did not toggle"


@cocotb.test(skip=GL)
async def test_three_cornered_pairs(dut):
    """All six beat pairs of the B rings give the expected beat periods."""
    await reset(dut)
    f = [1 / (2 * h) for h in HALF_NS[1]]
    for x, y in [(0, 1), (0, 2), (0, 3), (1, 2), (1, 3), (2, 3)]:
        cfg = ui(xsel=x, ysel=y, rtype=1, en=1, beat=1)
        dut.ui_in.value = cfg
        await Timer(5000, unit="ns")
        val = await measure(dut, cfg)
        expected = f[y] / abs(f[x] - f[y])
        assert (val >> 14) & 1 == 0, f"B{x}/B{y}: unexpected overflow"
        assert abs((val & 0x3FFF) - expected) <= 3, f"B{x}/B{y}: {val & 0x3FFF} vs {expected:.1f}"


@cocotb.test(skip=GL)
async def test_run_all_of_type(dut):
    """X = Y runs all four rings of the selected type, and only those."""
    await reset(dut)
    dut.ui_in.value = ui(xsel=1, ysel=1, rtype=0, en=1)
    await ClockCycles(dut.clk, 2)
    assert int(dut.user_project.osc.en_a.value) == 0b1111
    assert int(dut.user_project.osc.en_b.value) == 0
    gate_ns = (1 << 10) * CLK_NS
    val = await measure(dut, ui(xsel=1, ysel=1, rtype=0, en=1))
    assert abs(val - gate_ns / (2 * HALF_NS[0][1])) <= 3
