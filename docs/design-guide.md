# SiliconForge design walkthrough

**What does the chip do?** A host writes short programs that specify which wire to drive, when to sample a response and how long to wait. After launch the chip generates the edges itself. A new transaction can change the bit order, polarity, timing, error path and even the role of each UIO pin by replacing the program.

The quickest demonstration uses two unrelated deadlines. An I²C target keeps its clock low for 100 µs. A UART transmitter still has to change its output about every 8.68 µs. Run the following from the repository root with Icarus, Make, Bash and Python 3.

```sh
make i2c_tb WAVES=0
```

Look for `UART while SCL held low`, `target still stretching` and finally `I2C response`. The expected values are `0052`, `0000` and `0096`. The [verification report](verification.md) covers the rest of the regression.

## 1. Follow a signal from the board

![Port directions, pin numbers and logical indices](pinout.png)

[Complete pin map and elaborated hierarchy](implementation.md)

![System architecture and signal directions](architecture.png)

[Open the seven editable pages in diagrams.net](architecture.drawio) using **File → Open From → Device**. Each block, label and wire is editable. The PNGs are exports of the individual pages.

| Path | Physical connections | What the hardware does |
|---|---|---|
| Programming | UI0 = active-low CS, UI1 = SCLK, UI2 = MOSI, UO0 = MISO | The serial port stays available while both engines run. UO0 always drives a value, so give it a dedicated return wire. |
| Input | UI3–7 and UIO0–7 | Two sampling stages in the system clock domain feed both processors. A level captured on clock k can affect execution on k+2. Short pulses can be missed. |
| Output | UO1–7 and UIO0–7 | Each processor requests 15 values and 15 drive bits. The router enforces disjoint ownership. Unowned dedicated outputs are zero. Unowned UIO pads have output enable low. |
| Lifecycle | CLK, RST_N and project enable ENA | Hold reset low across several clocks after selection. Reset or deselection gates off UIO and zeros UO immediately. A clock edge clears control state. Reload after power loss. |

There are **13 readable and 15 writable program indices**. UIO0–7 are counted in both totals. Reading index 8 samples UI3, while writing index 8 drives UO1. Use a UIO index when a program must observe the wire it drives.

The fixed serial host port programs the chip. The SPI **example** is a separate controller made from firmware on UIO pins. A host can therefore query status while the example is generating its own SPI clock.

## 2. Turn firmware into edges

![Private program store, sequencer, counters and byte paths](engine.png)

Each engine owns a 64-word store, a program counter, two timers, two shifters and two four-byte queues. A queue is a first-in, first-out buffer (FIFO). The host fills TX and drains RX. The running program uses PULL and PUSH to move bytes between those buffers and its shifters.

Consider [SPI mode 0](../firmware/spi0.asm). Assemble it with `python3 tools/assembler.py firmware/spi0.asm`. These are the steady-state instructions from `build/spi0.lst`.

| PC | Word | Assembly | Work on the issue clock | Clocks |
|---|---|---|---|---:|
| 04 | 311B | `out mosi 28` | Put the next TX bit on UIO1, MSB first | 28 |
| 05 | 2002 | `high sck 3` | Raise UIO0 | 3 |
| 06 | 521A | `in miso 27` | Shift the synchronized UIO2 value into RX | 27 |
| 07 | 1000 | `low sck 1` | Lower UIO0 | 1 |
| 08 | 91C4 | `loop 8 bit` | Return to PC 04 until eight bits have been exchanged | 1 |

SCK is high for 3 + 27 clocks. Its steady low interval spans LOW, LOOP and the following OUT, or 1 + 1 + 28 clocks. At 60 MHz the result is **1 MHz**. A one-clock change to a branch or a delay changes the waveform. The SPI peer checks both the 30-clock half period and 60-clock bit period.

The same issue logic can instead wait for an external level, branch on a sampled bit or signal the other core. [ISA encodings](isa.md) and the [engine timing rules](architecture.md) describe the exact costs and fault behavior.

## 3. Load two independent jobs

![One START frame launches two firmware images on disjoint pins](concurrent-load.png)

This is the setup used by the concurrent case in [system_tb.sv](../test/system_tb.sv). The equivalent Python call below assumes a four-byte mode-0 transfer function connected to the programming pins. See the [GPIO adapter](programming.md#gpio-adapter).

```python
from pathlib import Path
from tools.assembler import assemble
from tools.host import Host

def launch_demo(transfer):
    host = Host(transfer)
    read = assemble(Path("firmware/i2c.asm").read_text())
    send = assemble(Path("firmware/uart_tx.asm").read_text())
    host.load((read, 0x0003, 0x03, [0xA0, 0x22, 0xA1]),
              (send, 0x0004, 0x00, [0x52]))
    return host
```

1. The host clears both engines, appends the two images, reads every word back and sets the masks. Bits 0 and 1 belong to engine 0. Bit 2 belongs to engine 1.
2. The START payload is `(10 << 9) | (61 << 2) | 3 = 0x14F7`. After validation, both engines issue their first instruction on the next clock.
3. Engine 0 pulls SDA low while SCL is high. The target holds SCL low for 6,000 clocks starting at the first SCL falling edge. An open-drain HIGH releases the line. Engine 0 waits until the synchronized physical SCL actually rises.
4. Engine 1 shifts 0x52 out on UIO2. The start bit, eight data bits and stop bit occupy 5,210 clocks. Engine 1 has its own instruction fetch and timer, so the I²C wait cannot delay those bits.
5. The target releases SCL. The controller sends address 0x50 for write, register 0x22, a repeated START and address 0x50 for read. It receives 0x96, sends a final NACK and STOP, then leaves the byte for the host.

![Measured simulation trace with SCL, local SCL drive, SDA and UART](concurrency.svg)

**Read the first two traces together.** During the stretch, the local low-drive request disappears while SCL stays low. That difference identifies the external target as the device holding the bus. To regenerate this plot from pins, run `make i2c_tb WAVES=1 VIEWER=true` and `python3 tools/trace.py`.

## 4. Change the protocol without rebuilding the chip

| Demonstration | Engine use and image size | What changes in software | Boundary of the demonstration |
|---|---|---|---|
| SPI | One engine, 12 words per mode | Edge order and idle polarity select modes 0–3 | One-byte full-duplex controller, MSB first |
| SPI target | One engine, 36 words | Wait for external SCK edges and shift in both directions | Four bytes under one CS pulse, point-to-point mode 0 |
| PS/2 | One engine, 25 words | Branch between even and odd parity paths | Device-to-host reception, one frame per load |
| I²C | One engine, 61 or 63 words | Open-drain masks, clock waits, ACK branches and delay values | Single-controller combined read at nominal 400 or 100 kHz, external pull-ups required |
| UART | Two engines for duplex, 10 TX + 12 RX words at 115,200 or 13 + 13 at 9,600 | LSB-first shifts, start detection, bit-center sampling and stop validation | One 8N1 frame per image, receiver wait timeout applies |
| JTAG | One engine, 34 words | A TMS path directs a test access port through an eight-bit data register scan | Fixed scan sequence with a modeled peer |
| Manchester | Two engines, 12 + 12 words | Each bit changes level at its midpoint. The receiver validates the opposite half. | Custom framing at nominal 1 Mbit/s, no continuous clock recovery |
| Echo and observer | Two engines, 8 + 6 words | Invert, loop back, exchange a sticky event and copy UI3 to UO1 | Exercises backpressure and one-shot synchronization |

All 17 [assembly files](../firmware) fit individually. The 100 kHz I²C image has **one word free**. A larger transaction may require shorter loops, host intervention or different hardware. A single engine updates at most one pin per instruction. Full-duplex UART consumes both engines in this implementation. See [pin masks and protocol details](firmware.md).

## 5. Match the design to Jane Street’s criteria

The [competition challenge and FAQ](https://blog.janestreet.com/protocol-emulator-asic-competition/) prioritize flexibility and ask for reproducible verification and clear documentation. The table distinguishes demonstrated behavior from handoff work.

| Criterion | Evidence in this repository | Remaining limit or action |
|---|---|---|
| Reprogram after fabrication | Writable instruction stores, [assembler](../tools/assembler.py), [host](../tools/host.py) and one simulation that loads successive protocols over pins | Volatile images. CLEAR aborts both engines. An independent post-freeze challenge remains open. |
| UART, SPI, I²C and concurrency | Test peers independently decode wire data. The stretch example measures two schedules at once. | SPI covers both roles. I²C is controller only. USB and 10 Mbit Ethernet are stretch goals outside the demonstrated set. Manchester alone does not establish Ethernet support. |
| Additional use cases | M5 added JTAG and Manchester using M4's RTL and assembler. PS/2 and SPI target firmware run on the M9 design. See the [historical comparison](verification.md#demonstrating-reprogrammability). | These were planned tests. No independent blind challenge result is claimed. |
| Pin budget and reset | [Pin map](../info.yaml), loader tests and formal ownership checks | Confirm board wiring, pulls, voltage compatibility and timing. |
| Clock and I/O | At 60 MHz a tick is about 16.67 ns. Alternating HIGH and LOW every tick would produce a 30 MHz square wave. | The FAQ's roughly 10 ns pad round trip and 66 MHz output estimate are planning numbers. Neither is a measured guarantee. No competition clock minimum is assumed. |
| IHP CMOS5L, at most 8×4 tiles | The manifest requests 8×4. Generic synthesis and simulation exercise the logic. | The planning estimate is roughly 32,000 logic cells. FPGA LUT counts cannot establish ASIC fit. Mapped fit, routed timing, GDS and precheck belong to the physical-design handoff. |
| Public deliverables | [RTL](../src), [tests](../test), [ISA](isa.md), [host commands](programming.md), [results](verification.md) and [license](../LICENSE) | Before submission, check the current FAQ, complete the write-up and publish the tested revision with passing Tiny Tapeout artifacts. |

**Timing handoff.** The firmware assumes 60 MHz. The starter [configuration](../src/config.json) still says 20 ns (50 MHz). At 50 MHz, a 60-clock SPI bit would run at 833 kHz and a 521-clock UART bit at about 95,969 baud. The teams need to agree on the clock before board use, then recheck firmware timing at that frequency.
