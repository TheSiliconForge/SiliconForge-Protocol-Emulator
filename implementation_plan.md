# Option A implementation plan

Use one 60 MHz domain. Keep the external programming interface independent of both processors. Commit each milestone locally after checking its deliverables. Physical design belongs to the downstream team.

| Commit | Work in order | Exit check |
|---|---|---|
| M1 | Record selection, scope and verification strategy | Cross-check competition FAQ and team notes against ideas.md |
| M2 | Define the 16-bit instruction format, write assembler and external host driver, assemble SPI then I²C then UART | Check encodings, branch bounds, malformed programs and 64-word limits |
| M3 | Implement one timed processor, duplicate it, integrate serial loader, pin ownership, open drain, FIFOs, reset and Tiny Tapeout wrapper | Compile, lint, synthesize generically and check for structural errors |
| M4 | Test over external pins, add Make targets and template regression | Exercise SPI modes, I²C transfers and stretching, UART duplex, reset, reload, conflicts and error handling. Compare pin observations against independent peers |
| M5 | Reuse the same RTL for additional protocols. Document timing, host, architecture and verification | Run regression and wave capture, record tool limitations and handoff checklist |

## Constraints and decisions

- Two private 64×16 stores. Reserve ui[2:0] and uo[0] for the host. Use direct physical pin indices with assembler aliases. A shared ownership check prevents drive conflicts.
- Use cycle counts for deadlines. Include instruction issue and loop overhead in firmware. Check peer behavior separately from host readback.
- Keep examples small enough to run autonomously after loading. Include a software check independent of RTL for timing or execution. Preserve the template's gate-level test entry point.
- Use Icarus for reproducible tests, GTKWave by default for individual benches, ModelSim batch as a second path and Verilator for lint. Track actual results separately from goals.
- Leave mapped area, timing closure, gate-level runs requiring the netlist, GDS and precheck explicitly identified if inputs are unavailable. Track the separate blind challenge from ideas.md and review the competition FAQ before submission.

## Milestone record

- M1 (`80af499`) recorded the choice and design envelope.
- M2 (`44de90c`) introduced the assembler, loader and initial serial protocol images.
- M3 (`e5bde06`) integrated the processors with the Tiny Tapeout wrapper.
- M4 (`c12b286`) established the hardware and assembler baseline. Review identified the need for explicit image lengths and an I²C STOP after NACK. START now verifies expected lengths. The revised images issue STOP before reporting the NACK fault.
- M5 (`c82110a`) adds JTAG and Manchester firmware, a simultaneous UART and stretched I²C demonstration, a GPIO adapter and the [verification report](docs/verification.md). Its RTL and assembler match M4.
- M6 (`4fdff19`) separates the loader, launch checks, router, instruction stores and queues. Six module benches and a FIFO proof complement the top-level checks.
- M7 (`4af3e9f`) checks UART timing, I²C clock periods and malformed traffic. The side-by-side comparison with M5 uses the same clock and external inputs.
- M8 (`3d24b64`) maps the [design and competition criteria](docs/design-guide.md) to editable diagrams, pin assignments and a concurrent transaction.
- M9 (`1c34167`) records the [verification matrix](docs/verification.md) and [pin-level transcript](docs/results/system.txt).
- M10 (`a413814`) keeps the RTL fixed, exercises every programmable pin, adds PS/2 and four-byte SPI target firmware, and verifies both suites against generic logic.
- M11 adds the [pinout and hierarchy](docs/implementation.md), the expanded verification report and the [handoff checklist](docs/handoff.md).

The original Option A sketch was refined to use explicit per-pin instructions, input and output shifters and fixed pin indices. There is no additional side-set field or general-purpose scratch register file. See [architecture limits](docs/architecture.md) and [the complete ISA](docs/isa.md).
