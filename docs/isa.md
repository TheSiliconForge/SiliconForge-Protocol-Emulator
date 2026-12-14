# SiliconForge instruction reference

Every instruction occupies one 16-bit word. The primary opcode is bits 15–12. The PC counts words. One tick is one rising system clock edge, approximately 16.67 ns at the 60 MHz design target. An operation issued at clock k with duration N allows the next issue at k+N.

```text
15       12 11        8 7                    0
+----------+-----------+----------------------+
| 1 to 8   | pin index |     duration - 1     |
+----------+-----------+----------------------+
| 9        | count - 1    | target address    |  two 6-bit fields
+----------+--------------+-------------------+
| D        |          duration - 1            |
+----------+----------------------------------+
```

## Instructions

P denotes a [pin index](programming.md), N a duration, and A an absolute word address in the loaded image. Pin instructions accept 1–256 ticks. Branch destinations use bits 5–0. All unspecified operand bits emitted by the assembler are zero.

| Hex | Source | Operation | Ticks |
|---|---|---|---|
| 0 | `halt` | Stop while retaining driven values | 1 |
| 1 | `low P N` | Drive zero | N |
| 2 | `high P N` | Drive one or release an open-drain pin | N |
| 3 | `out P N` | Output TX bit 7, shift TX left and fill zero | N |
| 4 | `outr P N` | Output TX bit 0, shift TX right and fill zero | N |
| 5 | `in P N` | Shift RX left, append input at bit 0 | N |
| 6 | `inr P N` | Shift RX right, insert input at bit 7 | N |
| 7 | `wait0 P N` | Wait for sampled low, then hold | missed samples + N |
| 8 | `wait1 P N` | Wait for sampled high, then hold | missed samples + N |
| 9 | `loop C A` | Counted back edge. Bits 11–6 contain C−1 | 1 |
| A | `jump A` | Unconditional branch | 1 |
| B | `pull` | Move oldest TX FIFO byte to TX shifter | 1 plus empty stalls |
| C | `push` | Copy RX shifter into RX FIFO | 1 plus full stalls |
| D | `delay N` | Hold 1–4,096 clocks | N |
| E | `jhigh P A` | Branch when input indexed by bits 11–8 is high | 1 |
| F000 | `signal` | Set own sticky peer event | 1 |
| F001 | `sync` | Wait for peer event | missed samples + 1 |
| F002 | `release` | Clear all drive bits on this engine | 1 |
| F003 | `fail` | Raise a fault and release this engine’s pins | 1 |
| F004 | `invert` | Complement the TX shifter | 1 |

Pin sampling, driving and shifting take place at issue, before the hold. IN and INR capture exactly one bit each. PUSH preserves RX. Eight new samples fully replace a previous byte. Partial words retain old bits. A wait faults after 65,536 consecutive misses. Invalid pin indices, out-of-bounds fetches and reserved special opcodes F005–FFFF also fault. HALT and FAIL both stop issue. Only FAIL sets fault and releases pins.

## Loops and assembler syntax

Place `loop` after the loop body. C is the **total** number of passes, including the first one, from 1 through 64. When the counter starts at zero the instruction loads C−1 and branches if nonzero. Subsequent visits decrement and branch until the result is zero. There is one counter per engine. Do not nest loops or branch out of a loop into another counted loop while the counter is live.

```text
pin data 4
pull
again:
out data 4
in data 1
loop 8 again
push
release
halt
```

This example uses pad 4 as a loopback with drive mask 0x0010. Each bit consumes six ticks including the branch. A complete byte transfer takes 52 ticks with ready queues. The loop word is 0x91C1, consisting of opcode 9, count field 7, and destination 1.

Use lowercase mnemonics, one statement per line. `#` begins a comment. Commas are optional. Place a label followed by a colon on its own line. Pin aliases and labels share one namespace. Numeric literals use Python integer syntax such as 42, 0x2a and 0b101010. The assembler resolves forward references, checks counts, pin ranges and branch addresses, and requires 1–64 instructions. It cannot prove program termination, loop discipline or physical timing.

```sh
python3 tools/assembler.py firmware/spi0.asm
cat build/spi0.lst
```

The listing shows hexadecimal PC and instruction word, then decimal issue cost. A plus sign marks a possible stall. The `.hex` file contains one four-digit word per line, starting at PC zero. The host sends each as a big-endian data field.
