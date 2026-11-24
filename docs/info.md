## How it works

This revision contains the Tiny Tapeout template's 8-bit
combinational adder. It serves as the baseline for validating
the SiliconForge project's simulation, physical design,
and documentation workflows.

The programmable protocol emulator is planned for a later revision.

The current top-level module is `tt_um_example`, implemented
in `src/project.v`.

### Inputs and outputs

- `ui_in[7:0]` supplies unsigned 8-bit operand A.
- `uio_in[7:0]` supplies unsigned 8-bit operand B.
- `uo_out[7:0]` carries the lowest eight bits of A + B.
- Bit 0 is the least significant bit of each operand and the result.

The output is calculated as:

`uo_out = (A + B) modulo 256`

Any carry beyond bit 7 is discarded.

All eight bidirectional pins are configured as inputs because
`uio_oe` is zero. The internal `uio_out` signals are tied to zero,
and their output drivers are disabled.

The adder is combinational and contains no stored state.
The module does not use `clk`, `rst_n`, or `ena` in its computation.
When either operand changes, the output updates after the
combinational propagation delay.

## How to test

Select the design using the Tiny Tapeout development board's
normal project-selection procedure.

Apply operand A to `ui_in[7:0]` and operand B to the
bidirectional pins `uio[7:0]`.

After allowing the output to settle, read `uo_out[7:0]`
and compare it with `(A + B) modulo 256`.

The following values are decimal:

| Operand A | Operand B | Expected output |
|-----------|-----------|-----------------|
| 0         | 0         | 0               |
| 5         | 3         | 8               |
| 15        | 1         | 16              |
| 127       | 1         | 128             |
| 255       | 0         | 255             |
| 255       | 1         | 0               |
| 255       | 255       | 254             |

No clock pulses are required for the adder operation.
The reset input does not change the adder's behavior.

For simulation, drive `ui_in` and `uio_in` with the test
operands, allow a settling interval, and check `uo_out`.
Also verify that `uio_oe` and `uio_out` remain zero.

## External hardware

Use the Tiny Tapeout development board with a suitable digital
stimulus source to drive the input operands. Read the outputs
using compatible digital inputs or a logic analyzer.

Follow the development board's voltage and connection requirements.
