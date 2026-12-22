# Verification report

**Tested revision `a413814`.** Both pin suites passed on RTL and generic synthesized logic. Together they ran **1,502,112 clocks and 570 labeled comparisons** plus in-line checks. See the [system transcript](results/system.txt), [interface transcript](results/interface.txt) and [handoff checklist](handoff.md). Counts refer to a single run of each workload, without counting repeats on different implementations.

## Run the checks

Use the repository root for all commands below. The main suite requires Bash, GNU Make, Icarus Verilog with vvp, and Python 3. No viewer or Python packages are required for `make test`.

```sh
make test                            # direct benches + generated programs + both pin suites + software
make unit-engine                     # processor in isolation
make engine_tb WAVES=0               # processor through the physical pin interface
make adverse_tb WAVES=0              # malformed traffic
```

For the extended suite, put Verilator and Yosys with ABC on PATH and install the [pinned packages](../test/requirements.txt) in a virtual environment. The run here used Icarus 12.0, Python 3.12.14, cocotb 2.0.1, Verilator 5.032 and Yosys 0.52.

```sh
python3 -m venv build/venv
source build/venv/bin/activate
python3 -m pip install -r test/requirements.txt
make verify                          # test + lint + both proofs + cocotb
bash test/compare_m5.sh              # optional, needs M5 in local Git history
make -j3 handoff                     # verify plus both generic simulations and transcript diffs
```

Each simulation target in the [Makefile](../Makefile) requires its PASS marker. Assertions in the benches call `$fatal` on mismatches. The system bench stops a deadlock after 3,000,000 cycles. Preserve logs before rerunning a target because its next run replaces them. The [CI workflow](../.github/workflows/test.yaml) runs `make test` and the cocotb suite. The lint, formal, M5 comparison and generic netlist results below are local runs.

### Existing local tool installation

If the tools were unpacked under `build/eda/usr` and the Python environment already exists, activate them from the repository root in each new Bash shell. Skip this step on systems with global EDA tools.

```sh
source build/venv/bin/activate
export PATH="$PWD/build/eda/usr/bin:$PATH"
export VERILATOR_ROOT="$PWD/build/eda/usr/share/verilator"
make verify
```

## Module tests

Run `make unit` for all six, or use one command below. Each direct SystemVerilog bench instantiates the named RTL and checks the module's ports. Transcripts are in `build/unit-<module>.txt`. The top-level wrapper is exercised separately through its pins.

| RTL and bench | Command | Stimulus and pass condition | Observed |
|---|---|---|---|
| [byte_fifo](../src/byte_fifo.v) · [bench](../test/unit/byte_fifo_tb.sv) | `make unit-byte_fifo` | Compare head, full and empty against a shifting reference. Cross depth 0–4 with idle, push, pop and simultaneous requests. Exercise pointer wrap, clear and 4,096 seeded steps. | PASS, 4,260 steps including setup and drain |
| [program_store](../src/program_store.v) · [bench](../test/unit/program_store_tb.sv) | `make unit-program_store` | Reject gaps, rewrites, locked writes and overflow. Inspect every host address. Fetch all words while hiding host reads. Clear and reload a shorter image. | PASS, 256 host addresses and 64 fetch addresses |
| [host_serial](../src/host_serial.v) · [bench](../test/unit/host_serial_tb.sv) | `make unit-host_serial` | Abort after each possible partial length. Perturb reply and RX validity after the header. Check bit order, final MOSI bit and exactly one commit even with extra clocks. | PASS, 31 aborted frames and 3 commits |
| [launch_control](../src/launch_control.v) · [bench](../test/unit/launch_control_tb.sv) | `make unit-launch_control` | Reject empty, wrong-length, disabled and conflicting launches. Retry valid dual and single launches. Test lock, ignored commands, reset and CLEAR. | PASS, expected start pulses, masks and flags |
| [pin_router](../src/pin_router.v) · [bench](../test/unit/pin_router_tb.sv) | `make unit-pin_router` | Select each lane and vary owner, reset, lock, MISO, request, level and open drain. The other core attempts the opposite value. Compare all three output vectors. | PASS, 15 × 3 × 64 = 2,880 cases |
| [engine](../src/engine.v) · [bench](../test/unit/engine_tb.sv) | `make unit-engine` | Inject invalid pins, FAIL, reserved words and a bad jump. Test the final legal WAIT sample and SYNC timeout. Hold for 4,096 and 256 clocks. Forbid early or duplicate FIFO effects and check HALT versus RELEASE. | PASS, six fault cases and both outcomes at clock 65,536 |

A simultaneous request uses the **pre-edge** occupancy. When full, the old head leaves and the write is ignored. When empty, the new byte enters and the read is ignored. A temporary fault-injection run removed the full guard in an isolated FIFO copy. The reference simulation detected a mismatch at step 145 and the induction run found a failing base case. The checked-in design retains the guard.

## Randomized instruction checks

`make isa` uses [isa_vectors.py](../test/isa_vectors.py) to generate 128 assembly programs with seed 2718. It builds the expected schedule from source operations independently of the assembled words. [isa_tb.sv](../test/isa_tb.sv) loads an engine, varies inputs and the peer signal, then compares value, drive, event, status and RX head on **31,278 clocks**. All passed. Use `build/isa.txt` for vectors and `build/isa-result.txt` for the result. On mismatch the bench reports the case and tick.

The generator varies pin numbers, shift direction, hold times, wait misses, branches, loop counts and HALT versus FAIL. The generated sources contain all 20 assembler mnemonics. This is constrained stimulus with a fixed program structure. It does not try every operand combination or prove arbitrary program correctness.

## Pin-level tests

[system_tb.sv](../test/system_tb.sv) drives [tt_um_siliconforge](../src/project.v) as an external host and peer. The host sends the assembled words over CS/SCLK/MOSI, checks readback and lengths over MISO, sets drive and open-drain masks, supplies payloads and issues START. No hierarchical writes preload program memory. The wired bus model resolves local drive and external lows with ideal pull-ups.

Run the commands in the table for focused debugging. Counts are from **individual** Icarus runs. Each starts with its own reset. The combined run shares initialization and retains the same simulated chip across reloads, so adding individual cycle counts gives a different total.

| Peer or task in the system bench | Command | What must happen | Result · cycles · labeled comparisons |
|---|---|---|---|
| `engine_test` | `make engine_tb WAVES=0` | TX overflow preserves the first byte. RX-full and TX-empty stall independently. Loopback returns CF through CA in order. Peer event reaches UO1. Word 65 is rejected, PC 64 faults and deselection invalidates the image. | PASS · 41,186 · 16 |
| `loader` | `make loader_tb WAVES=0` | Reject gaps, truncation and mask conflicts. Ignore writes while locked. Reset during loading and execution. A stuck input faults and releases drive. | PASS · 73,677 · 9 |
| `spi` | `make spi_tb WAVES=0` | All four CPOL/CPHA combinations exchange independent bytes. Check idle clock, CS edges, 30-clock half periods and 60-clock bit periods. | PASS · 43,711 · 16 |
| `i2c` and `target_byte` | `make i2c_tb WAVES=0` | Check START, A0, 22, repeated START, A1, 96, final NACK and STOP. Measure steady write periods of 150 and 600 clocks. Require release during stretching and fault after first-address NACK. UART finishes sending 52 during a 6,000-clock stretch. | PASS · 180,305 · 33 |
| `uart` | `make uart_tb WAVES=0` | Check every TX tick and bit centers for 8N1 at 6,250 and 521 clocks per bit. RX accepts 512 and 530 clocks per bit at the faster setting. A low stop bit must fault. | PASS · 155,530 · 23 |
| `jtag` and `manchester` | `make extra_tb WAVES=0` | Check 19 TMS values and independent TDI 39 and TDO B6. Check both halves of every bit in four Manchester frames and compare the second processor’s decoded byte. | PASS · 107,880 · 106 |
| `i2c` and `malformed_rx` | `make adverse_tb WAVES=0` | NACK the register byte and read address separately. Require STOP, fault and both lines released. Reject a 50-tick false UART start and a Manchester bit with no midpoint transition. RX must remain empty. | PASS · 132,063 · 24 |
| Original tasks in sequence | `make system_tb WAVES=0` | Reload the same pair of processors across all scenarios. Require the final PASS, every comparison, all in-line checks and no watchdog. | **PASS · 734,286 · 227** |

### Interface and firmware extension suite

Run `make interface_tb WAVES=0` to exercise [interface.svh](../test/interface.svh) through the same host and top-level pins. **PASS at 767,826 clocks with 343 labeled comparisons.** The [captured log](results/interface.txt) includes expected values and cycle numbers.

| Task | Expected outcome | Result |
|---|---|---|
| `pin_walk` | Walk a single high level across the 13 UIO/UI read indices and pack the samples using INR. Select each of 15 output indices in turn and compare UO, UIO and OE. Deselect between active edges. | PASS, correct ordering and safe outputs |
| `ps2` | Valid bytes 00, 01, D3 and A5 at 6,000, 4,800, 3,600 and 4,000 clocks per bit. Inject a bad start, parity errors on both parity paths and a bad stop. | PASS, four bytes accepted and four frames faulted with RX empty |
| `spi_target` | Three independent pairs of 32-bit payloads with CS held low and seeded 20–40 tick half-periods. Then abort during byte one and supply a further SCK edge. | PASS, 12 bytes each direction, correct ordering, MISO release and abort fault |

### Reading the evidence

The system seed starts at 12345. Check the cycle in square brackets and compare the hexadecimal values on each line. For example, the [standalone I²C test](../test/system_tb.sv) observes the following events.

| Clock | Observation | Interpretation |
|---:|---|---|
| 51,680 | START with SCL high | Engine 0 begins the register read. |
| 56,640 | UART byte 0052, stop high, SCL low | Engine 1 met its deadline while the other job was blocked. |
| 57,769 | SCL output enable 0 | The emulator has released SCL while the target holds it low. |
| 60,544 | Repeated START with SCL high | The controller changes from write to read. |
| 63,498 | STOP with SCL high | The controller ends the transaction. |
| 64,132 and 64,467 | STATUS low nibble 4, then RX 0096 | The processor stopped with data pending and no fault. The host received the expected byte. |

In the combined transcript these events have later timestamps. A status nibble of 2 means fault with no queued byte. This is the required **passing** outcome in the malformed-receiver tests. A zero RX byte by itself cannot distinguish an empty queue from valid data. See [STATUS and commands](programming.md).

To inspect a failure, rerun only its suite with `make i2c_tb WAVES=1 VIEWER=true` (substitute the failing target). Open `build/i2c.vcd` with [system.gtkw](../test/system.gtkw). Inspect `bus`, `oe`, `ext` and the host reply around the logged cycle. The simulator clock half-period is 8,333 ps, approximately 60 MHz. See the [concurrent trace](concurrency.svg).

## Independent checks and synthesis

| Layer | Command and evidence | Observed result |
|---|---|---|
| Encoding and host validation | `python3 tools/check.py` · [checks](../tools/check.py) | PASS. Known encodings, 12 malformed assembler inputs, GPIO framing, MISO reply and invalid load parameters |
| Python host and independent traces | `make cocotb` · [test.py](../test/test.py) · `test/results.xml` | PASS, 1 test, 0 failed, 0 skipped. Seeds 23 and 71 matched 376 and 331 clocks, including release |
| Historical RTL comparison | `bash test/compare_m5.sh` · [script](../test/compare_m5.sh) · `build/m5/system.txt` and `build/m5/interface.txt` | PASS. The original M5 and current top received the same inputs. UO, UIO data and UIO enables agreed at falling-edge samples throughout both suites |
| RTL lint | `make lint` · Verilator | PASS with DECLFILENAME suppressed for the template wrapper filename |
| Wrapper invariants | `make formal` · [ownership.ys](../formal/ownership.ys) · `build/formal.log` | PASS, temporal induction length 2 |
| FIFO correctness | `make formal` · [fifo.ys](../formal/fifo.ys) · `build/fifo-formal.log` | PASS, temporal induction length 1 |
| Generic synthesis | `make synth` · `build/synth.log`, `build/netlist.v` | PASS, structural check and 7,036 generic cells in the complete hierarchy |
| Generic netlist | `make -j3 handoff` · `build/netlist.txt` and `build/netlist-interface.txt` | PASS, both suites matched RTL through their final PASS lines |

The Python model generates requested high, low, idle and branch intervals before assembly. It checks both engines’ UIO data and enables every clock through release. Its scope is the generated timing subset. The M5 comparison checks a larger set of transactions, but a shared implementation error can survive a comparison between versions. Independent pin peers and reference models check expected behavior.

The transcripts omit the simulator-specific finish message. After `make -j3 handoff`, verify both baselines in Bash.

```sh
diff -u docs/results/system.txt <(sed -n '1,/^PASS system/p' build/system.txt)
diff -u docs/results/system.txt <(sed -n '1,/^PASS system/p' build/netlist.txt)
diff -u docs/results/interface.txt <(sed -n '1,/^PASS interface/p' build/interface.txt)
diff -u docs/results/interface.txt <(sed -n '1,/^PASS interface/p' build/netlist-interface.txt)
grep -c 'expected=' build/system.txt build/interface.txt
```

All four diffs should be empty. The final command should report 227 and 343. Exact randomized payloads can vary across simulators. Historical ModelSim runs belong to the M5 report and were not rerun for this revision.

## What the proofs cover

The [wrapper proof](../formal/ownership.ys) forces reset at the first clock and substitutes arbitrary values for both engine outputs. It checks [top-level](../src/project.v) and [router](../src/pin_router.v) assertions together after flattening.

- While locked, masks are disjoint. Effective drive requests never overlap.
- A configured open-drain lane cannot drive high. While unlocked, UIO enables and protocol outputs are inactive.
- Reset or deselection disables UIO and zeros UO, including the host return. UIO data has no external effect when its enable is zero.
- A locked clock without CLEAR or reset preserves lock, ownership masks and open-drain configuration.

The [FIFO reference](../formal/fifo_properties.vh) starts with CLEAR and then permits arbitrary push, pop, data and clear inputs. A linear shift register tracks accepted bytes using its own occupancy. Assertions compare occupancy against pointer distance, bound it by four, check flags and head, and relate every occupied circular slot to the reference. This prevents a corrupted byte behind the head from escaping the proof.

Look for `Induction step proven: SUCCESS!` in **both** formal logs. Yosys can try a shorter induction length before succeeding. The proofs do not establish full instruction semantics, liveness, analog behavior or protocol compliance.

## Demonstrating reprogrammability

M4 froze the original hardware and assembler. M5 added JTAG and Manchester. Compare these two fixed revisions because later work reorganized the RTL.

```sh
git diff --exit-code c12b286 c82110a -- src tools/assembler.py
make extra_tb WAVES=0
git diff --exit-code 1c34167 a413814 -- src info.yaml tools/assembler.py
make interface_tb WAVES=0
```

Both diffs were empty. M10 added PS/2 receive and SPI target firmware without changing the M9 RTL, pin assignment or assembler. The same compiled simulator runs both suites. For a blind extension, freeze the RTL and assembler, have another person specify a new transaction with timing bounds and randomized peer inputs, then publish the image, traces and failures. Record any required opcode or hardware change. No independent blind trial is claimed.

## Physical-design handoff

The tested model assumes ideal pull-ups, no metastability and no pad or cell delays. Generic Yosys gates cannot establish 8×4 fit or frequency. The firmware target is 60 MHz while the starter constraints specify 20 ns (50 MHz). Reconcile that discrepancy before sign-off. Mapped area, routed timing, Tiny Tapeout GDS, precheck, [technology gate-level regression](../test/README.md) and electrical board validation remain separate work.
