# SiliconForge protocol emulator

Two independent processors turn short programs into precisely timed digital I/O. A host can replace either program by reloading the chip through four pins. The same RTL implements SPI, I²C, UART, a JTAG data-register scan and a Manchester link.

**[Explore the architecture, worked example and competition checklist](docs/design-guide.md)** · [Editable draw.io diagrams](docs/architecture.drawio)

**Try the concurrency test first.** Engine 0 releases SCL and waits for the I²C target to let it rise. Engine 1 transmits 0x52 during the wait. The lower trace shows the eight data bits in wire order, least significant first. The plot comes from the simulated pins.

![UART byte sent while SCL is held low](docs/concurrency.svg)

## Run the tests

Run GNU Make from the repository root with Bash, Python 3, Icarus Verilog and GTKWave on PATH. The main tests need no Python packages. Each individual target prints the transcript, saves it under `build/`, then opens GTKWave after a pass. Close the viewer to return to Make. Use `WAVES=0` for a terminal-only run without VCD generation.

```sh
make i2c_tb
make spi_tb WAVES=0
make uart_tb SIM=modelsim WAVES=0
make test
```

| Target | What it checks |
|---|---|
| `make engine_tb` | FIFOs, peer events, dedicated pins, store boundary and reselection |
| `make loader_tb` | Image length, mask conflict, write lock, timeout and reset |
| `make spi_tb` | Four clock modes with independent transmit and receive payloads |
| `make i2c_tb` | Combined read, concurrent UART, stretching, ACK, NACK and STOP |
| `make uart_tb` | Duplex 8N1, baud mismatch and framing error |
| `make extra_tb` | JTAG scan and four Manchester frames |
| `make system_tb` or `make tt_um_siliconforge_tb` | All of the above in one simulation |
| `make test` | Whole RTL suite and assembler checks, headless by default |
| `make asm` | Assemble every example into hexadecimal words and annotated listings |
| `make lint` | Verilator RTL lint |
| `make formal` | Yosys induction proof of wrapper properties |
| `make synth` | Yosys structural check, generic cell count and netlist |
| `make netlist_tb WAVES=0` | Same pin tests on the generic netlist, slower than RTL |

For ModelSim put `vlib`, `vlog` and `vsim` on PATH and append `SIM=modelsim` to an RTL bench. The default is `SIM=icarus`. Both use the same SystemVerilog testbench. Use `make spi_tb VIEWER=true` to produce a VCD without opening a window. GTKWave opens with [a signal layout](test/system.gtkw). Zoom to fit, then zoom into the end of the programming frames to inspect transfers. Bench failures return nonzero.

The optional [cocotb test](test/README.md) exercises the Python host and checks individual clock cycles using an independent reference trace. Run it after activating the environment.

```sh
python3 -m venv build/venv
source build/venv/bin/activate
python3 -m pip install -r test/requirements.txt
make -C test
```

## Program the chip

1. See the [pin map and host commands](docs/programming.md). Select the design and apply reset before loading.
2. Pick an example from [the firmware guide](docs/firmware.md). Run `python3 tools/assembler.py firmware/spi0.asm` and inspect `build/spi0.lst`.
3. Use [Host.load](tools/host.py) to write and read back the words, set drive masks, queue data and start both engines on one clock. An external host supplies a four-byte SPI transfer function.
4. Check status and drain responses. Loading again aborts both engines and clears their FIFOs. There is no persistent program after power loss.

![Architecture overview](docs/architecture.png)

## Design and evidence

- [Architecture and timing](docs/architecture.md) · [Instruction set](docs/isa.md) · [Firmware and limits](docs/firmware.md)
- [Verification results and reproducibility](docs/verification.md) · [Tiny Tapeout quick reference](docs/info.md)
- [Design alternatives](ideas.md) · [Milestones](implementation_plan.md) · [License](LICENSE)

The design targets 8×4 IHP CMOS5L tiles with a nominal 60 MHz clock. RTL, firmware and verification are in scope here. The physical-design team still needs to check technology-mapped area, set timing constraints, close timing, run the Tiny Tapeout GDS flow and precheck, and simulate the final netlist. No frequency or area sign-off is implied by the generic synthesis result.
