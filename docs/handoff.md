# RTL handoff for physical design

**Ready to begin CMOS5L implementation.** The tested source and verification baseline is M10, `a413814`. M11 adds documentation and drawings. The synthesizable RTL, manifest and assembler match M9. The new firmware and checks require no hardware changes.

## First decision for the physical-design owner

The program timing assumes **60 MHz**. The current [starter configuration](../src/config.json) has `CLOCK_PERIOD` set to **20 ns**, which targets **50 MHz**. Before evaluating timing, use a period appropriate to 60 MHz (approximately 16.667 ns) and check the effective clock in the timing reports. Include input and output timing assumptions. A passing 20 ns run alone cannot establish the firmware target.

| Program | Clocks per unit | At 60 MHz | At 50 MHz |
|---|---:|---:|---:|
| SPI controller bit | 60 | 1 MHz | 833.3 kHz |
| I²C fast write bit, unstretched | 150 | 400 kHz | 333.3 kHz |
| I²C standard write bit, unstretched | 600 | 100 kHz | 83.3 kHz |
| UART TX bit | 521 | 115,163 baud | 95,969 baud |

The [competition FAQ](https://blog.janestreet.com/protocol-emulator-asic-competition/) allows the designer to choose the clock. If timing requires a lower frequency, agree on the revised clock with the firmware team, recalculate the delays, update the declared clock and rerun the timing checks. Pad and mux estimates do not cover all external paths.

## Implementation inputs

| Item | Handoff value |
|---|---|
| Technology and allocation | Tiny Tapeout IHP 130 nm CMOS5L, 8 × 4 tiles |
| Top module | `tt_um_siliconforge` in [project.v](../src/project.v) |
| Synthesis source list | [info.yaml](../info.yaml), seven Verilog sources in `src/` |
| Elaboration | [12 instances including top](implementation.png), one rising-edge clock domain |
| Storage | Two private 64 × 16 instruction stores, four 4 × 8 FIFOs, no SRAM macro |
| I/O | [24 data pins](implementation.md), plus `clk`, active-low `rst_n` and selector `ena` |
| External wiring | [Per-protocol table](implementation.md#firmware-wiring). UO0 drives continuously. UIO requires per-bit output enables. |
| Proof guards | Leave `FORMAL`, `FIFO_PROOF` and `COMPARE_M5` undefined in synthesis. Exclude test sources. |

Use the RTL from the manifest as the design input. The generated `build/netlist.v` is a generic **simulation** artifact. It has no technology-specific cell delays.

## Front-end acceptance

| Check | Evidence |
|---|---|
| Elaboration | Icarus Verilog-2005 compiled the manifest source list. Yosys checked the hierarchy and port widths. |
| Direct verification | Six component benches, 128 generated programs covering all 20 mnemonics, assembler and GPIO tests passed. |
| Pin-level verification | [System](results/system.txt) and [interface](results/interface.txt) suites passed. Together they ran 1,502,112 clocks and 570 labeled comparisons. |
| Independent checks | cocotb pin traces and M5 side-by-side output comparisons passed. |
| Static and formal | Verilator lint and both Yosys induction proofs passed. |
| Generic synthesis | Structural check passed with 7,036 generic cells. Both synthesized simulation transcripts matched RTL. |

From the repository root with the [verification tools](verification.md#run-the-checks) active, run `make -j3 handoff`. The final line must report `PASS handoff`. Use `bash test/compare_m5.sh` for the optional history comparison in a Git checkout that contains M5. The ZIP includes everything needed for the ordinary handoff target. It omits Git history and installed tools.

## Review during implementation

1. Check mapped area, utilization and congestion. Pay particular attention to the two combinational instruction read muxes and the decode-to-output paths. A synchronous SRAM substitution would change the fetch timing.
2. Review synchronization and reset. CS, SCLK, MOSI and protocol pins are sampled in two stages. SCLK acts as data. Keep the sampling stages intact and review asynchronous input constraints, bus coherence and physical placement. The engine sees a captured level two clock edges later.
3. Check the immediate paths from reset and deselection to UIO enable and UO. Verify that the reset pulse also spans rising clock edges. Memories rely on invalidated lengths and pointers rather than initialized array bits.
4. Review output enables, open-drain release timing, external pull-ups and the real pad and mux delays. The digital tests use ideal pull-ups.
5. Run the Tiny Tapeout flow, check routed timing and precheck, and retain the reports with the tested commit. Use the resulting technology netlist for [gate-level verification](../test/README.md). Return any failing paths or changed timing assumptions to the RTL team before finalizing.

**Still pending for submission.** Technology-mapped fit, routed timing, final GDS, passing precheck and technology gate-level evidence belong to the next stage. The PDF requires a public repository and the final write-up. Confirm the submission instructions before the 18 January 2027 deadline at 11:59 pm AoE.
