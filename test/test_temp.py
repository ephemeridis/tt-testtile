# SPDX-FileCopyrightText: © 2026
# SPDX-License-Identifier: Apache-2.0
#
# RTL tests use behavioural ring models (RTL_SIM) with known half-periods:
#   S0 3.70 ns, S1 4.90 ns, S2 5.50 ns, S3 10.0 ns, heater rings 1.3 ns
# Gate-level tests never enable a ring (zero-delay rings would hang the
# simulator); they check reset state and the measurement sequencer only.

import os

import cocotb
from cocotb.clock import Clock
from cocotb.triggers import ClockCycles, Timer

GL = os.environ.get("GATES") == "yes"
SEL = 0x80  # uio[7]: experiment select
CLK_NS = 20
HALF_NS = [3.70, 4.90, 5.50, 10.0]


def ui(ssel=0, en_sel=0, heat=0, en_all=0, start=0):
    return (ssel & 3) | (en_sel << 2) | ((heat & 3) << 3) | (en_all << 5) | (start << 7)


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
    val = await measure(dut, ui(ssel=0, en_sel=0), gsel=0)
    assert val == 0, f"count with sensor off = {val}"


@cocotb.test(skip=GL)
async def test_each_sensor(dut):
    await reset(dut)
    gate_ns = (1 << 10) * CLK_NS
    for r in range(4):
        expected = gate_ns / (2 * HALF_NS[r])
        val = await measure(dut, ui(ssel=r, en_sel=1), gsel=0)
        dut._log.info(f"sensor {r}: count {val}, expected ~{expected:.1f}")
        assert abs(val - expected) <= 3, f"sensor {r}: {val} vs {expected:.1f}"


@cocotb.test(skip=GL)
async def test_longer_gate(dut):
    await reset(dut)
    gate_ns = (1 << 14) * CLK_NS
    expected = gate_ns / (2 * HALF_NS[3])
    val = await measure(dut, ui(ssel=3, en_sel=1), gsel=1, timeout_cycles=40000)
    assert abs(val - expected) <= 3, f"{val} vs {expected:.1f}"


@cocotb.test(skip=GL)
async def test_heater(dut):
    await reset(dut)
    # heater off: indicator static (internal signal; uio[6] is an input on this tile)
    await Timer(2000, unit="ns")
    assert int(dut.user_project.temp.heat_ind.value) == 0
    # heater at full level: indicator must toggle, sensor reading unaffected in RTL
    cfg = ui(ssel=0, en_sel=1, heat=3)
    dut.ui_in.value = cfg
    first = int(dut.user_project.temp.heat_ind.value)
    toggled = False
    for _ in range(400):
        await Timer(10, unit="ns")
        if (int(dut.user_project.temp.heat_ind.value)) != first:
            toggled = True
            break
    assert toggled, "heater indicator did not toggle"
    expected = (1 << 10) * CLK_NS / (2 * HALF_NS[0])
    val = await measure(dut, cfg, gsel=0)
    assert abs(val - expected) <= 3


@cocotb.test(skip=GL)
async def test_heater_hold_across_experiments(dut):
    """Heater set in the temperature experiment keeps running in the oscillator one."""
    await reset(dut)
    dut.uio_in.value = 0x80
    dut.ui_in.value = ui(heat=3)
    await ClockCycles(dut.clk, 4)
    dut.uio_in.value = 0x00          # switch to oscillator experiment
    dut.ui_in.value = 0x20           # osc core: enable, inverter ring 0
    await ClockCycles(dut.clk, 4)
    assert int(dut.user_project.heat_hold.value) == 3
    hdiv0 = int(dut.user_project.temp.hdiv.value)
    await ClockCycles(dut.clk, 60)
    assert int(dut.user_project.temp.hdiv.value) != hdiv0, "heater stopped after switching"
    # oscillator measurement still works with the heater on
    gate_ns = (1 << 10) * CLK_NS
    dut.ui_in.value = 0x20 | 0x80    # osc core: start
    await ClockCycles(dut.clk, 4)
    dut.ui_in.value = 0x20
    for _ in range(20000):
        await ClockCycles(dut.clk, 1)
        if done(dut):
            break
    val = 0
    for b in range(4):
        dut.uio_in.value = b         # uio[7] = 0 keeps the oscillator experiment
        await Timer(1, unit="ns")
        val |= int(dut.uo_out.value) << (8 * b)
    exp = gate_ns / (2 * 3.70)
    assert abs(val - exp) <= 2, f"osc ring 0 with heater on: {val} vs {exp:.1f}"
    # back to temperature experiment with heat 0 turns it off
    dut.uio_in.value = 0x80
    dut.ui_in.value = ui(heat=0)
    await ClockCycles(dut.clk, 4)
    assert int(dut.user_project.heat_hold.value) == 0
