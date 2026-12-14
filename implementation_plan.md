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
- Leave mapped area, timing closure, gate-level runs requiring the netlist, GDS and precheck explicitly identified if inputs are unavailable. Document AI assistance and the separate blind challenge from ideas.md.
