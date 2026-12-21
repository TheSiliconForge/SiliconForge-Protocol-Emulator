# SiliconForge | Choosing a programmable protocol processor

> **Decision recorded in M1.** The team chose A. This document preserves the original proposals. See the [implemented architecture](docs/architecture.md) for final behavior.

**Recommendation — A, two independent I/O processors.** Each runs a different program at full clock speed. One can receive a UART frame while the other handles a stretched I²C transfer. Both can run entirely different code after a reload. The main uncertainty is the cost and read latency of two instruction memories. Choose B if four simultaneous slower tasks matter more, C for fast reactions to external events, or D for data-dependent packet processing.

This is a design comparison. All sizes and rates below are proposals or arithmetic estimates. No RTL, synthesis or timing results are claimed.

![Four alternatives showing where programs live and how operations reach pins](docs/architecture-options.png)

[Editable Graphviz diagram](docs/architecture-options.dot)

## What would convince a judge?

The supplied competition specification puts flexibility first and gives substantial weight to verification and clear writing (pp. 5–6). Our strongest demonstration would be **one hardware build, multiple firmware images, then a protocol chosen by someone else**.

1. Demonstrate SPI, I²C and UART in that order. Keep every protocol state, frame format and timing sequence in loadable code.
2. Record the RTL revision, compiled simulator checksum, ISA and assembler version. Ask a teammate to specify a new digital protocol within published pin, timing and storage limits after that freeze.
3. Assemble the new source using existing instructions. Load through external pins into the same running simulation. Exchange randomized payloads with an independent peer. Publish source, binary, resource use, annotated trace and pass/fail results. Record any required hardware changes as a failed attempt.
4. Separately demonstrate a known extension such as Manchester encoding and decoding. This tests mid-bit transitions and timing recovery. Keep it separate from the blind challenge.

## Design envelope

| Constraint | Design consequence |
|---|---|
| IHP 130 nm CMOS5L, Tiny Tapeout IHP Verilog template, maximum 8×4 tiles (p. 2) | Target 8×4. The starting template adder used 1×1. Roughly 32 × 1,000 logic cells is a planning estimate. FPGA LUT counts cannot establish ASIC fit. Compare mapped cell area early, including storage and read multiplexers. |
| 8 inputs, 8 outputs, 8 bidirectional pins plus clock and reset (pp. 4–5) | Expose separate input, output and output-enable paths. Core supply is 1.2 V. Demo board I/O is 3.3 V. Document external pull-ups and any level shifting. |
| Board supports 60 MHz (p. 4) | Use a single clock and synchronous enables. One tick is about 16.67 ns. Estimated 10 ns pad/mux round trip and roughly 66 MHz output ceiling are unmeasured. A pin toggled every tick makes a 30 MHz square wave. Budget input synchronization, peer delay and jitter separately. |
| State lost on deselection (p. 5) | Explicit active-low reset on every fresh run. Reload after selection. Keep outputs safe until the host validates an image and starts execution. |
| Public open-source submission by 18 January 2027, 11:59 pm AoE (pp. 2, 5–6) | Include RTL, tests, tools, examples, ISA and verification results. Complete the submission write-up against the current FAQ. Physical design is outside our scope. The submission still needs a passing Tiny Tapeout GDS flow and precheck from the physical-design team. Gate-level simulation is strongly recommended. |

## A common programming interface

Reserve input pins 0–2 for host select, serial clock and data in, and output 0 for serial data out. That leaves five dedicated inputs, seven dedicated outputs and all eight bidirectional pins for programs. A small fixed loader works even when program memory is empty. It samples a slow host link in the core clock domain. Specify host setup, hold and clock limits before board use.

The host halts execution, releases pins, writes indexed words, reads them back and checks the image before issuing START. Track image length and reject incomplete loads, invalid entry points and conflicting pin assignments. Reset clears validity, FIFO pointers, execution state and output enables. Uninitialized memory remains inaccessible. During execution the host can push payloads, drain received bytes and inspect errors without rewriting code. Buffer finite demonstrations locally and measure sustained host throughput separately.

All options use synchronized external inputs, registered outputs, per-pin direction and a hardware open-drain mode that permits only drive-low or release. A released line must be read back from the pin. Use external pull-ups on SDA and SCL. Capture narrow events only within a documented minimum pulse width. Provide a host abort independent of firmware waits.

Each option includes our own assembler with labels, range checks, pin declarations, listing, binary image and host loader. The execution model determines what the assembler needs to check.

## A — Two independent timed I/O processors

**Structure.** Give each core a private 64 × 16-bit writable instruction store, program counter, two scratch registers, loop counter, delay timer, separate TX/RX shifters and small byte FIFOs. A pin mapper assigns each logical signal to a physical pin. Both cores can observe an input. Reject overlapping drive masks before starting. Two event flags let the cores coordinate without polling the host.

**Programming model.** Encode a primary operation and optional simultaneous clock/control-pin update in one word. Use generic SET, SHIFT, SAMPLE, WAIT, BRANCH, LOOP, PUSH, PULL and SIGNAL operations. Longer delays use a timer register. Define exactly when pins change and when samples enter the shifter. Charge branch and FIFO cycles in the assembler listing. A waiting core freezes its own state while the other continues.

**Example.** For SPI mode 0, preload MOSI with SCLK low. Raise SCLK, sample MISO after a programmed offset, then lower SCLK while shifting out the next bit. Loop for the selected width. For I²C, replace the clock-high action with release followed by a bounded wait for observed SCL high. For UART, split TX and RX across the two cores for full duplex.

**Why choose it.** Timing is local and independently testable. Rewriting one program can turn a transmitter into a pulse-width decoder while its companion generates test traffic. Two independent blocking tasks are the natural limit. Full-duplex UART can occupy both.

**Deciding experiment.** Assemble the longest initial program, including error paths. Check that it fits 64 words and that branch timing works with the chosen memory latency. The stores alone contain 2,048 bits. Compare mapped flip-flop storage with a synchronous memory implementation before promising one instruction per tick. If area is tight, measure smaller stores against real programs first.

## B — Four hardware threads on one datapath

**Structure.** A fixed rotating scheduler issues one instruction per clock from a shared 128 × 16-bit program store. Each thread has its own PC, shifters, counters, flags, FIFO and pin mask. Pipeline tags carry the thread ID through fetch and execution. Idle slots stay idle to preserve timing.

**Programming model.** Assemble several entry points into a single image. Multiple threads may execute the same routine with different pin maps and timing constants. One thread gets a slot every four clocks, or 15 million slots/s at 60 MHz. Per-thread sticky edge flags retain events between slots. Repeated edges can merge, so count overruns.

**Example.** Run UART TX, UART RX, SPI controller and I²C controller together. A stretched clock consumes only the waiting thread’s slots. Load a different routine into the next image to replace SPI with a custom parallel handshake.

**Tradeoff and test.** Sharing saves duplicated execution logic but adds context multiplexers. At 5 MHz SPI there are only three slots per bit including loop overhead. Test all four threads with coincident edges, blocked FIFOs and branches. Verify that one thread cannot alter another’s issue times or registers. Choose this if concurrency is the headline demonstration.

## C — Event-driven microcode processor

**Structure.** Start with 32 writable rules of 48 bits each. Index by current state with two candidate rules per state. Match a selected synchronized edge, pin level, timer expiry or counter condition. Execute one action bundle that can update outputs and enables, shift data, reload a timer and select the next state. Give simultaneous matches explicit priority.

**Programming model.** Our assembler converts named states and guarded transitions into rule pairs. Reject excess fan-out and flag unreachable states or ambiguous priorities. A generic counter repeats a state sequence for an entire byte. Longer decisions take extra states.

**Example.** SPI alternates timed phases. UART detects a falling edge, validates the start bit halfway through and samples at bit intervals. I²C waits for SCL high with timeout as the second rule. A new pulse decoder can classify a falling edge by whether it precedes a timer deadline.

**Tradeoff and test.** A single transition can perform several operations at once. Branch-heavy framing can exhaust 16 states quickly. Compile the complete repeated-start I²C example and test an edge arriving one tick before, on and after timeout. Measure the path from rule lookup through priority selection to registered action. Choose this for reactive protocols with compact state graphs.

## D — Small CPU with timestamped I/O

**Structure.** Pair an 8-bit CPU and 128 × 16-bit writable program store with a free-running 16-bit timer, edge-capture FIFO and eight-entry output queue. Each output record contains a deadline, pin mask, values, enables and an optional input-sample mask. A comparator commits the next record at its deadline. Input records preserve time and sampled pins.

**Programming model.** Assemble arithmetic, XOR, shifts, conditional branches, capture reads and scheduled writes. Software calculates absolute deadlines from the previous deadline to avoid cumulative loop drift. Limit future deadlines to less than half the timer range, about 546 µs at 60 MHz. Flag late writes and queue overflow. Use a programmable stop condition for finite sequences.

**Example.** Queue SPI edges ahead of time and schedule input samples. Generate UART from a running fractional bit-time accumulator. For I²C, queue only through SCL release, wait for captured high and schedule subsequent actions relative to that observation. New firmware can measure inter-edge intervals and replay a transformed waveform.

**Tradeoff and test.** Strong for checksums, variable fields and capture/replay. Sustained traffic depends on CPU refill speed. At 5 MHz SPI, two records per bit leave six CPU clocks per record and eight records buffer only four bits. Test worst-case refill, timer wrap and late responses. Choose this if processing captured data matters more than fast feedback.

## Performance questions that distinguish the options

These are internal budgets for proposed demonstrations. They exclude electrical qualification and do not guarantee achievable rates.

| Initial demonstration | 60 MHz budget | Acceptance evidence |
|---|---|---|
| SPI controller, modes 0–3, full-duplex bytes | Start at 1 MHz, 60 ticks/bit. Explore 5 MHz, 12 ticks/bit. | Check first and last edges, chip select, bit order and MISO setup with independent peer delays. Sweep speed until margins fail. |
| I²C single controller, 7-bit reads and writes | 600 ticks/bit at 100 kHz and 150 at 400 kHz. Program low and high durations separately. | Check START, repeated START, ACK/NACK, STOP, clock stretching and stuck-low timeout. Assert that neither line ever drives high. |
| UART TX and RX, 8N1 | 6,250 ticks/bit at 9,600 baud. At 115,200 use five 521-tick intervals and one 520-tick interval per six bits on average. | Randomize start phase and baud mismatch. Check false starts, framing errors, back-to-back bytes and FIFO overflow. |

For A, a 1 MHz SPI bit gives 30 clocks per half-period. For B the same bit gives 15 slots total, so alternate seven and eight slots or select a slower exact divider. For C count transitions per bit and states per transaction. For D check both average work and the longest interval without queue service. Publish the limiting case for the selected architecture.

## Verification and documentation expected with any choice

- Compare instruction retirement or rule execution against a small independent software model. Separately decode pin traces with peers that know the protocol but never inspect internal state. This catches shared mistakes in firmware and the processor model.
- Run directed and seeded randomized tests. Cross protocol settings with FIFO pressure, asynchronous input phase and reset during load, wait and transfer. Check reset safety, exclusive pin ownership, bounded memory access and FIFO ordering with assertions. Use formal checks where practical.
- Provide portable self-checking Verilog/SystemVerilog benches for ModelSim and an open-source simulator. The proposed default is Icarus Verilog. Each `make moduleName_tb` prints configuration, seed, transactions, expected and actual results, cycle counts and a summary, then opens GTKWave. `WAVES=0` skips dumping and viewing. Failures return a nonzero status.
- Document assembly through pin traces, timing equations, external wiring, errors, measured limits, reproducible commands and remaining gaps. Include the assembler source and a worked example for every demonstrated protocol. Consider target roles after the baseline passes.

## Sources and scope

- Jane Street, Benjamin Devlin and Anish Singhani, *Protocol Emulator ASIC Competition Specifications*, supplied six-page copy. Page 1 suggests RP2040 PIO and TI Sitara PRU as inspiration. Pages 2–3 cover rules and entry, pp. 4–5 cover implementation constraints, and pp. 5–6 cover judging and submission. SRAM is allowed subject to fit and precheck. Coordinate macro power and sign-off with the physical-design team if selected.
- Team’s handwritten WhatsApp image dated 14 December 2026 supplies the pin sketch, 60 MHz preference, explicit reset, custom assembler and initial protocols. The separately named `some-main-points.pdf` was unavailable. The processor requirement comes from the team. The FAQ also permits other architectures.
- Commit `20ed969` contains the starting template configuration and adder RTL. The four designs, memory depths, loader pin assignments and performance experiments are proposals for selection.
