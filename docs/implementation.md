# RTL implementation and pinout

[System architecture](architecture.md) · [Programming guide](programming.md) · [Firmware](firmware.md) · [Verification](verification.md) · [Editable diagrams](architecture.drawio)

## Pinout

![All 24 logical pins and the three wrapper controls](pinout.png)

Page 5 of the drawing follows the port order in [project.v](../src/project.v) and the assignment in [info.yaml](../info.yaml). It shows the digital interface visible to a selected Tiny Tapeout project. For package positions or connector orientation, use the board documentation.

| Bit | Input `ui_in` | Output `uo_out` | Bidirectional pad | UIO ownership bit |
|---:|---|---|---|---:|
| 0 | Host CS, active low | Host MISO | UIO0, read/write 0 | 0x0001 |
| 1 | Host SCLK | Write 8 | UIO1, read/write 1 | 0x0002 |
| 2 | Host MOSI | Write 9 | UIO2, read/write 2 | 0x0004 |
| 3 | Read 8 | Write 10 | UIO3, read/write 3 | 0x0008 |
| 4 | Read 9 | Write 11 | UIO4, read/write 4 | 0x0010 |
| 5 | Read 10 | Write 12 | UIO5, read/write 5 | 0x0020 |
| 6 | Read 11 | Write 13 | UIO6, read/write 6 | 0x0040 |
| 7 | Read 12 | Write 14 | UIO7, read/write 7 | 0x0080 |

**How to read the table.** Bits refer to the physical vector in each column. Assembly operands select a logical index. For example, `in 8 1` samples UI3 and `high 8 1` drives UO1 if the engine owns mask bit 8 (`0x0100`). The two commands refer to different wires. Dedicated output indices 8–14 use ownership bits `0x0100` through `0x4000`. Only indices 0–7 share a physical pad for reading and writing.

| Control | Origin and polarity | Behavior |
|---|---|---|
| `clk` | External, rising edge | One clock domain. The 60 MHz firmware target gives about 16.67 ns per tick. |
| `rst_n` | External reset, active low | Assert across several rising edges on each fresh selection. This resets state without assuming initialized flip-flops. |
| `ena` | Tiny Tapeout selector, active high | Low forces the same safe output behavior as reset. Selection after power loss requires reset and reload. |

The 24 data pins are eight UI, eight UO and eight UIO. Clock and reset are separate. ENA is supplied by the project selector. There are no additional external pins for programming. The host uses three UI bits and one UO bit, leaving five dedicated inputs, seven dedicated outputs and eight bidirectional pads for firmware.

## Implementation hierarchy

![Elaborated module hierarchy with both private stores and four queues](implementation.png)

In the diagram, the first line of each immediate child gives its instance name and the second gives its Verilog module. The design has **seven module types and twelve instances including the top**. A generate loop in `project.v` creates the two engines.

| RTL source | Path relative to the top | Count | Responsibility |
|---|---|---:|---|
| [project.v](../src/project.v) | `tt_um_siliconforge` | 1 | Reset, input sampling, command enables, response mux, peer connections |
| [host_serial.v](../src/host_serial.v) | `host` | 1 | Sample mode-0 serial edges and latch one reply and one commit per frame |
| [launch_control.v](../src/launch_control.v) | `control` | 1 | Match lengths, check disjoint ownership, lock configuration and start selected engines |
| [engine.v](../src/engine.v) | `processors[i].core` | 2 | Issue instructions, count delays and waits, branch, shift, signal and drive pins |
| [program_store.v](../src/program_store.v) | `processors[i].core.store` | 2 | Append and read back while unlocked, fetch by PC while locked |
| [byte_fifo.v](../src/byte_fifo.v) | `processors[i].core.tx_fifo`, `processors[i].core.rx_fifo` | 4 | Buffer four bytes per direction per engine |
| [pin_router.v](../src/pin_router.v) | `router` | 1 | Qualify drives with lock and ownership, implement open drain, route MISO and gate outputs |

### From selection to the first instruction

```mermaid
flowchart TD
    R["Select, reset and reload"] --> L["Unlocked: append words, verify, set masks and queue TX"]
    L --> S{"START committed?"}
    S -->|No| L
    S -->|Yes| V{"Enabled set nonempty, enabled lengths valid and masks disjoint?"}
    V -->|No| J["Set rejected bit and keep configuration unlocked"]
    J --> L
    V -->|Yes| K["Lock both stores and start enabled cores"]
    K --> I["Next rising edge: each selected core issues word 0"]
    I --> E{"Per-core outcome"}
    E -->|Continue or stall| A["Run independently with host FIFO access"]
    A --> E
    E -->|HALT| H["Stop and retain drive"]
    E -->|Fault| F["Stop and release drive"]
    K -.-> C["Global CLEAR, reset or deselection can interrupt any locked state"]
    C --> L
```

The diagram groups behavior for the reader. There is no centrally scheduled execution state machine. The lock stays set even after both cores stop. CLEAR while selected invalidates both images and queues. After deselection, reselect the project and reset before programming. A host command reaches the engines only on the last synchronized rising edge of a complete frame. See [the frame diagram](host-frame.png).

## Follow one bidirectional wire

![Per-lane permission checks, pad output, enable and input feedback](pin-routing.png)

UIO is physically bidirectional. The Verilog interface separates each lane into `uio_in[k]`, `uio_out[k]` and `uio_oe[k]`. The router implements the following behavior for a selected, powered design.

| Effective request | Output | OE | Observed wire |
|---|---:|---:|---|
| Unlocked, unowned or RELEASE | 0 | 0 | External device or pull-up |
| Push-pull LOW | 0 | 1 | Low |
| Push-pull HIGH | 1 | 1 | High |
| Open-drain LOW | 0 | 1 | Low |
| Open-drain HIGH | 0 | 0 | High only when all drivers release and a pull-up is present |

Reset and deselection immediately force OE low and UO to zero. UIO data can retain its old value until the next clock, but the pad driver is disabled. A HALT instruction keeps a driven value, so issue RELEASE first when a transfer should end in high impedance. UO outputs have no high-impedance mode.

**Example.** Set engine 0 mask and OD to `0x03` for SCL and SDA. A HIGH request on SCL clears its output enable. The programmed WAIT1 observes the synchronized physical line, so an external target can still hold SCL low. At the same time engine 1 may own UIO2 with mask `0x04` for UART. [See the captured waveforms](concurrency.svg).

## Firmware wiring

The assignments below are alternatives loaded through the same host. Reusing a pad for another protocol requires a suitable program and external wiring. One engine cannot take a pad owned by the other.

| Example | Inputs to chip | Outputs from chip | External requirement |
|---|---|---|---|
| Programming host | UI0 CS, UI1 SCLK, UI2 MOSI | UO0 MISO | Dedicated MISO return, mode 0 |
| SPI controller | UIO2 MISO | UIO0 SCK, UIO1 MOSI, UIO3 CS | Matching mode 0–3 peer |
| SPI target | UIO0 SCK, UIO1 MOSI, UIO3 CS | UIO2 MISO | Point-to-point mode 0, four preloaded bytes |
| I²C controller | UIO0 SCL, UIO1 SDA | Same two pads, open drain | Pull-ups on both lines |
| UART duplex | UIO3 RX | UIO2 TX | Compatible digital levels, 8N1 |
| PS/2 receive | UIO5 clock, UIO6 data | None | Pull-ups and level translation if the peer uses 5 V |
| JTAG scan | UIO3 TDO | UIO0 TCK, UIO1 TMS, UIO2 TDI | Matching data register and chain length |
| Manchester | UIO4 sampled by engine 1 | UIO4 driven by engine 0 | Shared pad, only one owner |

The demo board uses 3.3 V digital I/O. The FAQ lists 1.2 V for the core supply. Use common ground and appropriate level translation. Never connect two push-pull outputs or apply a 5 V signal directly to a 3.3 V input.

## Check the mapping

Run `make interface_tb WAVES=0`. The [pin walk](../test/interface.svh) sets one input at a time, reads the two packed sample bytes through MISO, then drives one output index at a time while checking UO, UIO data and OE. It also tests deselection between clock edges. The [router unit bench](../test/unit/pin_router_tb.sv) separately sweeps ownership and drive modes.
