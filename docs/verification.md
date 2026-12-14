# Verification report

## Reproduce the results

Use the [root Makefile](../Makefile) with the commands below. A successful system run ends with `PASS system` and the cycle count. Each comparison prints its cycle, expected value and observation. Transcripts and generated images live in the ignored `build/` directory. Copy transcripts elsewhere before reusing a target if comparing simulator versions.

```sh
make test
make system_tb SIM=modelsim WAVES=0
make lint
make formal
make synth
make netlist_tb SIM=modelsim WAVES=0
```

| Evidence | Observed result |
|---|---|
| Icarus 12.0 and ModelSim Intel FPGA Starter 2020.1, RTL | Both passed the expanded system suite at 602,234 cycles. The Icarus log contains 202 labeled comparisons plus in-line checks |
| Assembler and host checks | Known encoding, malformed sources, bounds, GPIO bit order and invalid image parameters passed |
| Tiny Tapeout cocotb 2.0.1 with Icarus | Two independent expected traces matched 376 and 331 cycles for seeds 23 and 71, including drive release |
| Verilator lint | Passed with the wrapper filename warning disabled. The template uses project.v |
| Yosys 0.33 | Structural check passed. Generic synthesis produced 7,467 cells, including two instruction stores |
| Yosys SAT | Temporal induction succeeded at step 2 for the wrapper properties below |
| Generic netlist with Icarus | Passed the M4 baseline suite at 480,825 cycles |
| Generic netlist with ModelSim | Passed the expanded suite at 602,234 cycles, zero simulator errors or warnings |
| Waveform export | Both RTL simulators generated SPI VCDs. GTKWave opened the ModelSim trace. The concurrency plot uses the Icarus I²C trace |

All 202 labeled comparisons matched across the expanded Icarus RTL, ModelSim RTL and ModelSim generic netlist runs, including their cycle numbers. To repeat the comparison, save each transcript before the next run, retain lines containing `expected=` and remove the ModelSim `# ` prefix.

The M4 baseline predates the concurrent UART test and the additional protocols. The current testbench includes both. All netlist results here use generic Yosys logic without cell delays. The technology-mapped CMOS5L implementation and its timing remain unverified.

## What the tests see

The [SystemVerilog bench](../test/system_tb.sv) uses only external pins. It writes every word over CS/SCLK/MOSI, reads it back through MISO, checks the image length, configures the masks and sends a START. It does not initialize internal state through simulator backdoors. The system suite reloads images within one simulation. A watchdog bounds deadlocks. The clock uses an 8,333 ps half-period, a rounded simulation approximation of 60 MHz.

| Area | Tested behavior | Deliberate adverse case |
|---|---|---|
| Loader | Sequential load, length and readback, selection, reload, lock | Empty, nonsequential and truncated loads, mask conflict, reset during transfer and execution, write while locked |
| Engine | Dedicated pins, sticky event, both FIFO directions, loopback and byte ordering | Full TX, stalled PUSH, empty PULL, 65th word rejected, fall-through beyond memory, stuck input timeout |
| SPI | Four modes, idle polarity, clock intervals, CS and both byte directions with seeded data | Different payload on the opposite wire, phase changes between images |
| I²C | Combined register read with START, repeated START, three ACKs, final NACK, STOP, open drain and clock stretching | NACK on first address must generate STOP and fault. During a 6,000-cycle stretch the other engine sends a byte |
| UART | Both baud settings, simultaneous TX/RX with independent data, external edges offset from the clock | 512 and 530 cycle peer bit periods at nominal 115,200 and a malformed stop bit |
| JTAG | 19 TMS samples through an eight-bit DR scan with TDI and TDO checked separately | Last bit exits Shift-DR |
| Manchester | Four seeded bytes, each half-bit sampled by the bench and a second processor decoding the physical pad | Both data-dependent branch paths must maintain the same bit length |

The SystemVerilog seed starts at 12345. Check the received payloads and timestamps in the transcript. The host and test peers share only pin-level behavior with the RTL. The digital model assumes ideal pull-ups, no analog delay and no metastability. Timing checks cover selected configurations. They do not constitute an exhaustive protocol compliance test.

### Independent software check

The [cocotb regression](../test/test.py) constructs random high, low and idle intervals and computes expected pin values by repeating the requested intervals, including one tick for each branch. It separately assembles the program and sends it with the real Python driver. It compares every tick of both engines against the expected values and output enables until both release. This catches wrong hold counts, branch bubbles, FIFO-independent scheduling errors and pin-routing mistakes. This model covers the generated instruction subset. It is not a complete ISA emulator.

### Formal scope

[The proof script](../formal/ownership.ys) replaces both engines with unconstrained outputs. It requires reset at the first sampled clock, then allows arbitrary external inputs. The assertions at the end of [project.v](../src/project.v) check the following invariants after initialization.

- Ownership masks cannot overlap while locked. Effective drive requests cannot overlap.
- A configured open-drain pad cannot source a high value.
- When unlocked, the protocol outputs are inactive. During reset or deselection all outputs and bidirectional enables are inactive.
- Lock and both mask sets remain stable after a locked clock without CLEAR or reset.

The proof covers the wrapper regardless of processor behavior. It does not establish correct instruction execution, liveness, analog glitch freedom or protocol conformance.

## Demonstrating reprogrammability

The baseline RTL and assembler were committed at `c12b286`. The JTAG and Manchester additions used the existing instruction set and did not change those files. Verify this with the following command from the project root.

```sh
git diff --exit-code c12b286 HEAD -- src/engine.v src/project.v tools/assembler.py
make extra_tb WAVES=0
```

These are planned extensions. For a blind evaluation, have another person specify a new transaction after the freeze, including permitted wires, timing tolerances and randomized input cases. Record the submitted firmware, image size, exact build revision, expected trace and failures. Use the same host command path. Count any required change to the hardware or opcode set as a failed attempt. No independent blind evaluation is claimed here.

## What remains for the team

- The front-end target is 60 MHz. The starter physical configuration still specifies 20 ns, equivalent to 50 MHz. Resolve the clock constraint and define external timing before physical sign-off. Review input synchronizers, reset behavior, pad timing and routing margins.
- Check mapped area and timing on the selected IHP CMOS5L library. A generic gate count cannot establish 8×4 fit. The design contains no SRAM macros.
- Run the Tiny Tapeout physical flow and precheck. Use the [template regression](../test/README.md) with its resulting gate-level netlist. Validate external electrical timing on the intended board.
- Before submission, audit the public repository and its license, provide passing GDS/precheck results and identify the final tested revision. The supplied competition PDF lists 18 January 2027, 11:59 pm AoE as the submission deadline.

## AI assistance

OpenAI Codex assisted with reading the supplied requirements, comparing architectures, writing RTL, assembly, host tools, testbenches, formal properties, diagrams and documentation, and running local verification. The team chose the architecture. The reported checks are reproducible software runs. Human review of the design, evidence and final submission remains important.
