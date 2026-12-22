# SiliconForge Protocol Emulator

**Two programmable I/O engines · 17 firmware images · Tiny Tapeout IHP CMOS5L**

[Design walkthrough](docs/design-guide.md) · [Pinout](docs/implementation.md) · [ISA](docs/isa.md) · [Firmware](docs/firmware.md) · [Verification](docs/verification.md) · [Handoff](docs/handoff.md) · [Team](#team)

SiliconForge runs short programs that drive wires, sample responses and count clocks. A four-wire host loads two independent 64 × 16-bit stores. Once launched, the engines keep their own deadlines even if one has to wait for another device.

## Pinout

![Eight inputs on the left, eight outputs on the right and eight bidirectional pads below](docs/pinout.png)

| External connections | Direction at chip | Role |
|---|---|---|
| UI0, UI1, UI2 | In | Host CS active low, SCLK, MOSI |
| UO0 | Out | Host MISO, continuously driven |
| UI3–7 | In | Read indices 8–12 |
| UO1–7 | Out | Write indices 8–14 |
| UIO0–7 | Bidirectional | Read and write indices 0–7, individual output enables |
| CLK, RST_N | In | Rising system clock and active-low reset |
| ENA | In from selector | Deselection disables UIO drive and zeros UO |

UIO pads count once in the 24 digital pins. ENA is a selector signal. [Full bit map, masks and external connections](docs/implementation.md)

## RTL modules

The design has seven module types and twelve instances, including the top-level wrapper. Each engine has a private program store, a transmit FIFO and a receive FIFO.

![RTL hierarchy showing the shared host, launch control, pin router and two engines with their stores and FIFOs](docs/implementation.png)

| Source | Instances | Purpose |
|---|---:|---|
| [project.v](src/project.v) | 1 | Tiny Tapeout wrapper, input sampling, replies and peer-event wiring |
| [engine.v](src/engine.v) | 2 | Instruction execution, timing, shifts, loops and fault handling |
| [program_store.v](src/program_store.v) | 2 | Private 64-word instruction stores with readback |
| [byte_fifo.v](src/byte_fifo.v) | 4 | Four-byte TX and RX queues for each engine |
| [host_serial.v](src/host_serial.v) | 1 | Mode-0 command frames and reply snapshots |
| [launch_control.v](src/launch_control.v) | 1 | Length validation, pin ownership and configuration lock |
| [pin_router.v](src/pin_router.v) | 1 | Drive permission, open drain, output enable and reset gating |

## Architecture

The host loads both engines through one serial port. Each engine fetches instructions from its own store and can wait on an input without stalling the other. Both engines can sample the same pin. The launch controller rejects overlapping output masks, and the pin router applies those masks to every drive request.

![Host, independent engines and output permissions](docs/architecture.png)

<details>
<summary>Inside one engine</summary>

![Instruction fetch, timers, shifters and byte queues](docs/engine.png)

[Instruction timing and execution](docs/architecture.md) · [Instruction set](docs/isa.md)

</details>

<details>
<summary>Bidirectional pin routing</summary>

![Drive permission, open-drain control and synchronized readback for one UIO pin](docs/pin-routing.png)

[Pin routing truth table](docs/implementation.md#follow-one-bidirectional-wire)

</details>

[Serial host timing](docs/host-frame.png) · [Seven editable draw.io pages](docs/architecture.drawio)

## UART and I²C running together

Engine 0 reads an I²C register on UIO0–1 while engine 1 sends `0x52` on UIO2. The trace starts just before the I²C START condition. Times assume a 60 MHz system clock.

![SCL stays low after the chip releases it. UART sends 0x52 and finishes before the target releases SCL.](docs/concurrency.svg)

| Time from I²C START | What to look for |
|---:|---|
| 0 µs | SDA falls while SCL is high. This marks START. |
| 0.18 µs | UART TX falls for the start bit. The eight data bits follow least significant bit first, `0 1 0 0 1 0 1 0` (`0x52`). |
| 1.50 µs | Engine 0 pulls SCL low. The target begins stretching the clock. |
| 2.97 µs | **SCL drive low** drops to zero. The chip has released SCL, but the target still holds the wire low. |
| 87.02 µs | The UART stop bit ends. TX stays high at idle, so there is no edge here. |
| 101.49 µs | The target releases SCL. Engine 0 resumes the transfer and later reads `0x96`. |

Run `make i2c_tb WAVES=1 VIEWER=true` followed by `python3 tools/trace.py` to regenerate the plot. [Follow the host frames and firmware instruction by instruction](docs/design-guide.md).

## What runs on the same RTL

| Firmware | Demonstrated operation | Pins |
|---|---|---|
| SPI controller | Modes 0–3, nominal 1 MHz | UIO0–3 |
| SPI target | Three full-duplex four-byte tests, one CS pulse per burst | UIO0–3 |
| I²C controller | Combined read, nominal 100 and 400 kHz, stretching and NACK handling | UIO0–1 |
| UART | Duplex 8N1 at nominal 9,600 and 115,200 baud | UIO2–3 |
| PS/2 receiver | Device clock, start, LSB-first data, odd parity and stop validation | UIO5–6 |
| JTAG | Eight-bit data register scan with 19 TAP clocks | UIO0–3 |
| Manchester | Custom framed transmitter and receiver at nominal 1 Mbit/s | UIO4 |

Rates assume a 60 MHz system clock. The SPI target and PS/2 receiver were added after the RTL freeze using the same assembler and instruction set. [Firmware limits and wiring](docs/firmware.md)

## Load and run

```mermaid
flowchart LR
    A["Assembly"] --> B["16-bit words"]
    B --> C["CLEAR, append and read back"]
    C --> D["Set masks and queue TX"]
    D --> E{"START valid?"}
    E -->|No| C
    E -->|Yes| F["Lock and run selected cores"]
    F --> G["Poll status and drain RX"]
    G -->|Reload| C
```

Select the project, idle CS high and SCLK low, then assert reset low for several clock edges. Reload after any power loss. [Try the two-word example](docs/programming.md#smallest-visible-test).

## Run the tests

Run GNU Make from the repository root with Bash, Python 3 and Icarus Verilog on PATH. Start with **`make test`**. It needs no Python packages or viewer. Individual system targets save a transcript in `build/` and open GTKWave by default. Use `WAVES=0` to run headlessly or `WAVES=1 VIEWER=true` to keep a VCD without opening a window.

```sh
make test
make interface_tb WAVES=0
make isa
```

| Target | What it checks |
|---|---|
| `make unit` | Six direct Icarus benches. Run one with `make unit-engine` or `make unit-byte_fifo` |
| `make isa` | 128 generated programs with cycle-by-cycle port checks |
| `make interface_tb WAVES=0` | Walk all logical I/O indices, receive PS/2 frames and exchange SPI bursts |
| `make engine_tb` | FIFOs, peer events, dedicated pins, store boundary and reselection |
| `make loader_tb` | Image length, mask conflict, write lock, timeout and reset |
| `make spi_tb` | Four clock modes with independent transmit and receive payloads |
| `make i2c_tb` | Combined read, concurrent UART, stretching, ACK, NACK and STOP |
| `make uart_tb` | Duplex 8N1, baud mismatch and framing error |
| `make extra_tb` | JTAG scan and four Manchester frames |
| `make adverse_tb` | Later I²C NACKs, UART false start and missing Manchester transition |
| `make system_tb` or `make tt_um_siliconforge_tb` | Original protocol, adverse, engine and loader cases in one simulation |
| `make test` | Component tests, randomized programs, both pin suites, assembler and GPIO host checks |
| `make asm` | Assemble every example into hexadecimal words and annotated listings |
| `make lint` | Verilator RTL lint |
| `make formal` | Yosys induction proofs for pin ownership, lock stability and FIFO contents |
| `make verify` | `make test` plus lint, both proofs and cocotb with its XML result check |
| `bash test/compare_m5.sh` | Compare all three output vectors each clock against M5 using local Git history |
| `make -j3 handoff` | Run verification and compare both RTL transcripts with generic Yosys netlist simulations |
| `make synth` | Yosys structural check, generic cell count and netlist |
| `make netlist_tb WAVES=0` | Same pin tests on the generic netlist, slower than RTL |

For ModelSim put `vlib`, `vlog` and `vsim` on PATH and append `SIM=modelsim` to an RTL bench. The default is `SIM=icarus`. Both use the same SystemVerilog testbench. Use `make spi_tb VIEWER=true` to produce a VCD without opening a window. GTKWave opens with [a signal layout](test/system.gtkw). Zoom to fit, then zoom into the end of the programming frames to inspect transfers. Bench failures return nonzero.

The optional [cocotb test](test/README.md) exercises the Python host and checks individual clock cycles using an independent reference trace. Run it after activating the environment.

```sh
python3 -m venv build/venv
source build/venv/bin/activate
python3 -m pip install -r test/requirements.txt
make cocotb
```

## Program the chip

1. See the [pin map and host commands](docs/programming.md). Select the design and apply reset before loading.
2. Pick an example from [the firmware guide](docs/firmware.md). Run `python3 tools/assembler.py firmware/spi0.asm` and inspect `build/spi0.lst`.
3. Use [Host.load](tools/host.py) to write and read back the words, set drive masks, queue data and start both engines on one clock. An external host supplies a four-byte SPI transfer function.
4. Check status and drain responses. Loading again aborts both engines and clears their FIFOs. There is no persistent program after power loss.

## Verification at a glance

| Check | Observed result |
|---|---|
| Direct module benches | 6 passed |
| Randomized instruction checks | 128 programs, 31,278 ticks |
| [System suite](docs/results/system.txt) | 734,286 cycles, 227 labeled comparisons |
| [Interface suite](docs/results/interface.txt) | 767,826 cycles, 343 labeled comparisons |
| Formal | Wrapper and FIFO induction passed |
| Generic synthesis | 7,036 generic cells, both pin transcripts matched RTL |

See the [verification matrix](docs/verification.md) for exact commands, tool versions, seeds and limitations.

## Design and evidence

- [Architecture and timing](docs/architecture.md) · [Instruction set](docs/isa.md) · [Firmware and limits](docs/firmware.md)
- [Verification results and reproducibility](docs/verification.md) · [Tiny Tapeout quick reference](docs/info.md)
- [Design alternatives](ideas.md) · [Milestones](implementation_plan.md) · [License](LICENSE)

The design targets 8×4 IHP CMOS5L tiles with a nominal 60 MHz clock. RTL, firmware and verification are in scope here. The physical-design team still needs to check technology-mapped area, set timing constraints, close timing, run the Tiny Tapeout GDS flow and precheck, and simulate the final netlist. No frequency or area sign-off is implied by the generic synthesis result.

## Team

| Name | Affiliation |
|---|---|
| Muhammad Waleed Akram | University of Engineering and Technology, Lahore |
| Rumali Siddiquia | University of Virginia, USA |
| Abdul Muiz | University of Engineering and Technology, Lahore |
