# Loading and controlling SiliconForge

## Wiring

Use a 3.3 V compatible host on the demo board. Connect a common ground. Select the project, provide the external clock, idle CS high and SCLK low, and assert active-low reset across several rising edges. Deassert reset before sending commands. Reapply reset and reload after each deselection. A software CLEAR can restart an already powered design.

| Physical pins | Direction | Program indices |
|---|---|---|
| UI0, UI1, UI2 | Host CS active low, SCLK, MOSI | Reserved |
| UO0 | Host MISO | Reserved, continuously driven |
| UIO0–7 | Bidirectional with independent enables | 0–7 for read and write |
| UI3–7 | Inputs | 8–12 when reading |
| UO1–7 | Outputs | 8–14 when writing |

Index 8 reads UI3 and writes UO1. They are separate physical pins. For true readback, use UIO. An ownership mask bit corresponds to a **program output index**. For example 0x0100 grants UO1. Open-drain configuration applies only to UIO. Connect SDA and SCL to external pull-ups. Do not share the continuously driven MISO line with another driver.

## Host transaction

![32-bit serial frame with the reply latch and commit edges](host-frame.png)

[Editable drawing, page 4](architecture.drawio). A deselection before edge 32 discards the partial request.

The host uses SPI mode 0, MSB first. Send exactly four bytes under one low CS pulse. The chip samples MOSI on rising SCLK and updates the reply after falling SCLK. The internal synchronizer needs multiple system clocks per phase. Begin with 1 MHz SCLK at a 60 MHz core clock. Keep CS low for at least five system clocks before the first rising edge and after the last falling edge, and high for at least five between commands. Allow at least five system clocks per half-period and present data early. These are simulation-based operating recommendations. Verify board timing before increasing speed.

| Byte | MOSI | MISO |
|---|---|---|
| 0 | Engine number in bit 7, command in bits 6–0 | Ignore |
| 1 | Word address, zero for other commands | Ignore |
| 2 | Data high | Reply high |
| 3 | Data low | Reply low |

The reply uses a snapshot after the header. A command commits on the 32nd synchronized rising edge. An earlier deselection of CS discards a partial frame. Extra clocks after commit are ignored until CS rises. Commands with no reply return zero in the data field. Examples use hexadecimal byte values.

| Command | Name | Effect |
|---|---|---|
| 01 | CLEAR | Abort both engines, release pins and invalidate stores, flags, masks and queues |
| 02 | APPEND | Accept a word only at the next sequential address, starting at zero |
| 03 | MASK | Set 15 allowed output bits for this engine |
| 04 | OD | Set the eight open-drain bits for this engine |
| 05 | START | Validate and start the selected engines together |
| 06 | TX | Enqueue low byte if space exists |
| 07 | RX | Return oldest available byte and pop on complete frame. Empty returns zero |
| 08 | STATUS | Return the status word below |
| 09 | READ | Return addressed instruction while unlocked. Invalid addresses return zero |

CLEAR and START are global. Add 0x80 to other command bytes for engine 1. Unknown commands are ignored. APPEND, MASK, OD and START are disabled after a successful START. To restart, CLEAR and reload both images. The host checks each word before launch because the serial link has no CRC.

START data is `(length1 << 9) | (length0 << 2) | enable_bits`. Each length uses seven bits and counts words. Bits 1 and 0 enable engines 1 and 0. For each enabled engine the supplied length must match its nonzero loaded length. At least one engine must be selected and the two masks must be disjoint even if one engine is inactive. A rejected START leaves configuration unlocked. A later valid START clears the rejection flag.

| STATUS bits | Meaning |
|---|---|
| 15 | Last START rejected |
| 14 | Configuration locked |
| 13–11 | Zero |
| 10–4 | Loaded length, 0–64 |
| 3 | TX FIFO full |
| 2 | RX FIFO has data |
| 1 | Execution fault |
| 0 | Running, including stalls |

Poll bit 2 before reading a byte since zero is valid data. Check bit 1 even when running has cleared. Set a host deadline for FIFO stalls and unbounded program loops.

## Smallest visible test

Send these frames in order to hold UIO0 high. The two instructions are `high 0 1` and `halt`. No target device is required.

```text
01 00 00 00     clear
02 00 20 00     append word 0
02 01 00 00     append word 1
09 00 00 00     expect 20 00 in reply bytes 2 and 3
09 01 00 00     expect 00 00
03 00 00 01     own UIO0
05 00 00 09     length 2, engine 0 enabled
08 00 00 00     expect 40 20 after halt
01 00 00 00     release UIO0
```

## Python host

The [driver](../tools/host.py) takes a synchronous callable that accepts four bytes and returns four captured bytes. An adapter must implement the CS and clock timing above. The [cocotb adapter](../test/test.py) provides an executable example using simulator pins. Supply a hardware adapter for your board.

```python
from pathlib import Path
from time import monotonic
from tools.assembler import assemble
from tools.host import Host

def spi_exchange(transfer, byte):
    host = Host(transfer)
    code = assemble(Path("firmware/spi0.asm").read_text())
    host.load((code, 0x000b, 0, [byte]))
    deadline = monotonic() + 0.1
    while monotonic() < deadline:
        status = host.cmd(8)
        if status & 2:
            raise RuntimeError("engine fault")
        if status & 4:
            return host.receive(0)
    host.cmd(1)
    raise TimeoutError("no SPI response")
```

Pass two tuples to `host.load` for concurrent execution. Each tuple contains program words, output mask, open-drain mask and up to four initial TX bytes. The host validates parameters before clearing, reads back every word and checks the lock after START. A second call replaces both programs.

### GPIO adapter

If the host has no suitable hardware SPI interface, use the included `gpio_transfer` helper. Configure CS, SCLK and MOSI as host outputs and MISO as a host input before calling it. Pass pin setters that accept 0 or 1, a MISO getter returning 0 or 1, and a half-period delay. For instance, with GPIO objects that expose `value` methods and the example function above, use the following.

```python
from time import sleep
from tools.host import gpio_transfer

transfer = gpio_transfer(cs.value, sclk.value, mosi.value, miso.value,
                         lambda: sleep(0.000001))
reply = spi_exchange(transfer, 0x35)
```

This deliberately slow path is suitable for preloading programs. Actual host scheduling can stretch every phase. The processor clock comes from a separate source. The host does not generate protocol edges after launch. The GPIO framing test uses simulated callbacks. Board pin assignment and electrical operation still need hardware validation.
