# Firmware guide

Every row below runs on the same two [processors](architecture.md). Names refer to [assembly files](../firmware). An index 0–7 means the corresponding UIO pad. Supply the masks as hexadecimal numbers and the TX bytes in queue order using [the programming guide](programming.md).

| Image | Pins | Drive / OD masks | Test payload or expected result |
|---|---|---|---|
| spi0 through spi3 | SCK 0, MOSI 1, MISO 2, CS 3 | 000B / 00 | One byte in each direction |
| spi_target | SCK 0, MOSI 1, MISO 2, CS 3 | 0004 / 00 | Four TX and four RX bytes under one CS |
| ps2_rx | Device clock 5, data 6 | 0000 / 00 | Validate start, odd parity and stop before PUSH |
| i2c, i2c100 | SCL 0, SDA 1 | 0003 / 03 | TX A0 22 A1, RX 96 with the test target |
| uart_tx, uart9600_tx | TX 2 | 0004 / 00 | One byte per image |
| uart_rx, uart9600_rx | RX 3 | 0000 / 00 | One start bit, eight data bits and one stop bit |
| jtag | TCK 0, TMS 1, TDI 2, TDO 3 | 0007 / 00 | TX 39, RX B6 with the test peer |
| manchester_tx, manchester_rx | Shared pad 4 | TX 0010 / 00, RX 0000 / 00 | One encoded byte and its decoded copy |
| echo, observer | Echo on pad 4, observer reads UI3 and writes UO1 | 0010 / 00, 0100 / 00 | Complement data and loop back, then notify observer |

## SPI controller

[SPI mode 0](../firmware/spi0.asm) drives CS high before initializing SCK, asserts CS, pulls a byte, then repeats a four-instruction body. For steady-state bits the clock is low for 1 + 1 + 28 ticks, including the previous LOW, LOOP and OUT. It is high for 3 + 27 ticks. The pin is sampled three ticks after the leading edge, allowing for the input sampling stages. CS stays asserted through the byte. The received byte is pushed once.

| Mode | Idle clock | MOSI changes | MISO sample phase |
|---|---|---|---|
| 0 | Low | Before rising edge | Rising |
| 1 | Low | After rising edge | Falling |
| 2 | High | Before falling edge | Falling |
| 3 | High | After falling edge | Rising |

All four images use 12 words and run at 1 MHz at the nominal core clock. Modes 1 and 3 place the shift after the first transition. An SPI peripheral must meet the external data window. The test peer changes data on the opposite phase or preloads the first bit. Load the payload before START to avoid stalling with CS low. These images implement MSB-first controller transactions. The target image below uses different firmware and a different ownership mask.

## SPI target with a continuous four-byte burst

[spi_target.asm](../firmware/spi_target.asm) reverses the controller pin directions. Connect a **point-to-point** mode-0 controller, start with CS high and SCK low, preload all four reply bytes, then launch. Send exactly 32 clocks under one low CS. The test uses 20–40 core ticks per half-period, including at least 20 ticks of initial CS setup. It samples MISO at each rising edge, holds MOSI through the high phase and waits 20 ticks after the final falling edge. Drain four RX bytes in order. One engine handles both directions.

Each byte uses its own eight-pass loop so the single loop counter never nests. The fourth PUSH fills the RX queue. RELEASE disables the MISO driver. If CS rises early, firmware detects it at a subsequent sampled high SCK and faults. With no further clock edge it can instead wait until timeout. **Do not share this MISO wire with another target.** This image cannot guarantee immediate asynchronous deselection. CLEAR or reset before recovering from a short transaction.

## PS/2 receive with parity in the program counter

[ps2_rx.asm](../firmware/ps2_rx.asm) keeps the clock and data pins passive. Connect pull-ups at compatible voltage levels and use a suitable level translator with a 5 V peer. Start while clock and data are high and begin the frame before the 65,536-clock wait timeout. The device supplies 11 falling edges for start, eight data bits LSB first, odd parity and stop.

```mermaid
flowchart LR
    A["Start low"] --> E["Even count of ones"]
    E -->|Data 0| E
    E -->|Data 1| O["Odd count of ones"]
    O -->|Data 0| O
    O -->|Data 1| E
    E -->|After bit 8| P["Expect parity 1"]
    O -->|After bit 8| Q["Expect parity 0"]
    P -->|Match| S["Check stop high"]
    Q -->|Match| S
    S -->|Valid| H["PUSH and HALT"]
    P -->|Mismatch| F["FAIL"]
    Q -->|Mismatch| F
    S -->|Low| F
```

The PC remembers whether the data so far contains an even or odd count of ones. A one switches paths. Both paths visit exactly one LOOP per data bit, sharing the remaining count. INR samples the bit and JHIGH tests the same wire one clock later, so data must remain stable across both samples. PUSH runs only on a valid start, parity and stop. Read STATUS before draining RX. A bad frame sets fault with RX empty. The test sweeps valid periods from 3,600 to 6,000 clocks and injects four invalid frames. This is a single-frame receiver with no keyboard command transmitter.

## I²C combined read

The [faster image](../firmware/i2c.asm) has 61 words and the [slower image](../firmware/i2c100.asm) has 63. Both assume a free, pulled-up bus and a single controller. The example reads register 0x22 from seven-bit address 0x50.

```text
START → A0 → ACK → 22 → ACK → repeated START → A1 → ACK
      → target sends 96 → controller NACK → STOP
```

The two address bytes include the direction bit. Ordinary write bit loops hold SCL low while changing SDA. HIGH releases SCL, then WAIT1 checks the synchronized clock. Its delay starts after SCL is observed high, so stretching extends the low phase. With ideal pull-ups and no stretch, the steady write loop takes about 150 clocks in the faster image and 600 in the slower one. The 60 MHz targets are approximately 400 and 100 kHz. ACK, turnaround and framing have separate durations.

For the ninth clock, the controller releases SDA and branches to the error path if it observes high. That path generates STOP, then executes FAIL. During a read the controller leaves SDA released for eight input samples and the final NACK. A clock held low past the hardware wait limit causes a fault and releases pins. The firmware does not implement arbitration, a bus-clear procedure or added delay for a particular board’s RC time. Verify rise times and timing margins before connecting a real target.

### Two independent schedules

![Simulated SCL, drive, SDA and UART on the same time axis](concurrency.svg)

The target holds SCL low for 6,000 core clocks from the first falling edge. SCL drive low drops to zero near the start of the stretch. The bus stays low because the peer still drives it. Engine 1 completes a UART frame for 0x52 at the same time. At approximately 100 µs the target releases SCL and engine 0 resumes the register read. The trace uses a digital pull-up model.

Recreate the plot using `make i2c_tb SIM=icarus WAVES=1 VIEWER=true` followed by `python3 tools/trace.py`. The script reads the actual VCD. It locates START and checks the UART bit centers before writing the SVG.

## UART

Load TX on engine 0 and RX on engine 1. Each works independently with a separate peer. For an external loopback, wire UIO2 to UIO3. The TX program holds idle high, then drives a low start bit, eight bits LSB first and one high stop bit. RX waits for low, validates the start near its midpoint and tests the stop level before pushing the byte. A false start or low stop executes FAIL. An idle receiver times out after about 1.09 ms without a start. Schedule traffic promptly.

| Nominal setting | Ticks per bit | TX rate at exactly 60 MHz |
|---|---|---|
| 115,200 | 521 | 115,163 baud, about −0.032% |
| 9,600 | 6,250 | 9,600 baud |

For 115,200, the data loop uses one output tick, 519 delay ticks and one branch tick. For 9,600 the delay spans two instructions. The test sweeps two additional input bit periods, 512 and 530 ticks. These finite checks give examples of tolerated mismatch. They do not establish a guaranteed operating range.

## Post-baseline examples

**JTAG.** [The scan program](../firmware/jtag.asm) holds TMS high for five TCK rising edges, enters Run-Test/Idle, then Select-DR, Capture-DR and Shift-DR. It shifts seven bits with TMS low and the last bit with TMS high to leave Shift-DR. It updates the register and returns to idle. The peer checks all 19 TMS samples, TDI order and the TDO byte. This is an eight-bit data-register scan. A particular device may require a different instruction, chain length or register width.

**Manchester.** [TX](../firmware/manchester_tx.asm) idles high, sends 60 low ticks and 60 high ticks, then sends each data bit followed by its inverse. TX reads its own pad after OUT and branches to the opposite level. Each path uses 30 ticks per half-bit including its branch costs. [RX](../firmware/manchester_rx.asm) uses the low start interval for alignment, samples the first half, and checks the opposite level during the second. A missing transition faults. A testbench observer independently checks both levels for every bit. This is a custom synchronous framing example with a 1 Mbit/s payload rate, without continuous clock recovery.

**Echo and observer.** The [echo program](../firmware/echo.asm) can keep running across FIFO refills. For each byte it complements TX, clocks bits through the physical pad, pushes RX and signals. The [observer](../firmware/observer.asm) waits for the first signal and copies a dedicated input to a dedicated output once. This example tests flow control and synchronization without any protocol-specific hardware.

## Adding another protocol

Start with a timing table of pin values, output enables, input windows and earliest valid response times. Convert durations to ticks, including each loop branch and synchronization delay. Choose input and output indices and disjoint masks. Fit one image per engine using the assembler listings. Test a peer with delayed and malformed responses, then demonstrate that a new host load changes the behavior without an RTL rebuild. If the program cannot meet the timing or fit in 64 words, record that constraint explicitly.
