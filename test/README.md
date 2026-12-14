# Verification entry points

Run the [main bench](system_tb.sv) from the repository root with `make system_tb WAVES=0`. See the [target list](../README.md) and [verification report](../docs/verification.md). This bench loads assembled firmware over the host pins. It runs on both Icarus and ModelSim.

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
