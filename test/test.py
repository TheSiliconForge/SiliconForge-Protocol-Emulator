"""Tiny Tapeout RTL and gate-level regression. Only package pins are observed."""
import random
import sys
from pathlib import Path

import cocotb
from cocotb.clock import Clock
from cocotb.task import bridge, resume
from cocotb.triggers import FallingEdge, ClockCycles, with_timeout

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "tools"))
from assembler import assemble
from host import Host


@cocotb.test()
async def timed_output(dut):
    """Use the actual host to send randomized pulse trains to both engines."""
    dut.ena.value = 1
    dut.ui_in.value = 1
    dut.uio_in.value = 255
    dut.rst_n.value = 0
    cocotb.start_soon(Clock(dut.clk, 16666, unit="ps").start())
    await ClockCycles(dut.clk, 10)
    dut.rst_n.value = 1

    @resume
    async def transfer(frame):
        reply = 0
        dut.ui_in.value = 0
        await ClockCycles(dut.clk, 6)
        for bit in f"{int.from_bytes(frame, 'big'):032b}":
            mosi = int(bit) << 2
            dut.ui_in.value = mosi
            await ClockCycles(dut.clk, 6)
            reply = 2 * reply + (int(dut.uo_out.value) & 1)
            dut.ui_in.value = mosi | 2
            await ClockCycles(dut.clk, 6)
            dut.ui_in.value = mosi
        await ClockCycles(dut.clk, 6)
        dut.ui_in.value = 1
        await ClockCycles(dut.clk, 6)
        return reply.to_bytes(4, "big")

    host = Host(transfer)
    for seed in (23, 71):
        rng = random.Random(seed)
        programs = []
        traces = []
        for pin in (4, 5):
            lines = ["start:"]
            expected = []
            for _ in range(5):
                high, low, idle = (rng.randint(1, 16) for _ in range(3))
                lines.extend([f"high {pin} {high}", f"low {pin} {low}", f"delay {idle}"])
                expected.extend([1]*high + [0]*(low+idle))
            lines.extend(["loop 3 start", "release", "halt"])
            traces.append((expected + [0])*3)  # one cycle for the loop branch
            programs.append((assemble("\n".join(lines)), 1 << pin, 0, []))

        async def monitor():
            while not int(dut.uio_oe.value):
                await FallingEdge(dut.clk)
            for t in range(max(map(len, traces))+1):
                drive, value = 0, 0
                for i, trace in enumerate(traces):
                    if t < len(trace):
                        drive |= 1 << (4+i)
                        value |= trace[t] << (4+i)
                assert int(dut.uio_oe.value) == drive, (seed, t, "OE", drive)
                assert int(dut.uio_out.value) == value, (seed, t, "DATA", value)
                await FallingEdge(dut.clk)
            dut._log.info("Seed %d matched %d dual-engine cycles", seed, t+1)

        observer = cocotb.start_soon(monitor())
        await bridge(host.load)(*programs)
        await with_timeout(observer, 50, "us")
        for core in range(2):
            assert await bridge(host.cmd)(8, core) & 15 == 0
