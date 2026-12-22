# Verification entry points

Run the [main bench](system_tb.sv) from the repository root with `make system_tb WAVES=0`. See the [target list](../README.md) and [verification report](../docs/verification.md). This bench loads assembled firmware over the host pins. It runs on both Icarus and ModelSim.

Use `make -j3 handoff` to run the complete front-end checks including both generic netlist simulations. For faster debugging, run `make isa` for randomized engine programs or `make interface_tb WAVES=0` for the pin walk, PS/2 receiver and SPI target. See the [handoff checklist](../docs/handoff.md).

## Component and compatibility checks

Run `make unit` from the repository root to exercise the six [direct benches](unit) without firmware. For a specific block, use `make unit-host_serial`, `make unit-launch_control`, `make unit-pin_router`, `make unit-program_store`, `make unit-byte_fifo` or `make unit-engine`. The separate `make engine_tb WAVES=0` target tests both processors through the host link.

With M5 available in local Git history, run `bash test/compare_m5.sh` from the root. The script reads the original files into `build/m5/`, gives the baseline modules distinct names and enables the dual-instance monitor in the system bench. No checkout change is needed.

## Tiny Tapeout cocotb flow

The separate [Python regression](test.py) uses the production assembler and host driver. It only observes wrapper ports and can therefore also check an externally generated Tiny Tapeout netlist.

```sh
# From the repository root
python3 -m venv build/venv
source build/venv/bin/activate
python3 -m pip install -r test/requirements.txt
make -C test
python3 -m cocotb_tools.check_results test/results.xml
gtkwave test/tb.fst test/tb.gtkw
```

The cocotb path retains the template's FST output. For a downstream gate-level run, supply the Tiny Tapeout netlist as `test/gate_level_netlist.v` and set `PDK_ROOT` to the installed CMOS5L PDK parent directory. Then use `make -C test GATES=yes`. The generic Yosys simulation uses a different netlist and is run with `make netlist_tb WAVES=0` at the root.
