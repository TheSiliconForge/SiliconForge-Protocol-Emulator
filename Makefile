SHELL := /bin/bash
.SHELLFLAGS := -eu -o pipefail -c
WAVES ?= 1
SIM ?= icarus
VIEWER ?= gtkwave
RTL := src/byte_fifo.v src/program_store.v src/engine.v src/host_serial.v src/launch_control.v src/pin_router.v src/project.v
BENCH := test/system_tb.sv
CASES := system engine extra spi i2c uart loader adverse interface
TESTS := $(addsuffix _tb,$(CASES))
.DEFAULT_GOAL := test
.PHONY: test asm lint synth $(TESTS)
test: WAVES=0
test: unit isa system_tb interface_tb
	python3 tools/check.py

# Direct component tests use Icarus and do not need firmware or a viewer.
UNITS := byte_fifo program_store host_serial launch_control pin_router engine
UNIT_TESTS := $(addprefix unit-,$(UNITS))
.PHONY: unit $(UNIT_TESTS)
unit: $(UNIT_TESTS)

$(UNIT_TESTS): unit-%: test/unit/%_tb.sv $(RTL)
	mkdir -p build
	iverilog -g2012 -s $*_tb -o build/unit-$*.vvp $^
	vvp build/unit-$*.vvp | tee build/unit-$*.txt
	@grep -q '^PASS $*\b' build/unit-$*.txt

.PHONY: isa
isa:
	mkdir -p build
	python3 test/isa_vectors.py
	iverilog -g2012 -s isa_tb -o build/isa.vvp test/isa_tb.sv $(RTL)
	vvp build/isa.vvp | tee build/isa-result.txt
	@grep -q '^PASS isa ' build/isa-result.txt

.PHONY: verify cocotb
verify: test lint formal cocotb

cocotb:
	$(MAKE) -C test
	python3 -m cocotb_tools.check_results test/results.xml

asm:
	python3 tools/assembler.py firmware/*.asm

lint:
	verilator --lint-only -Wall -Wno-DECLFILENAME $(RTL)

synth:
	mkdir -p build
	yosys -p 'read_verilog $(RTL); synth -top tt_um_siliconforge; check -assert; stat; write_verilog -noattr build/netlist.v' | tee build/synth.log

build/system.vvp: $(RTL) $(BENCH) test/interface.svh
	mkdir -p build
	iverilog -g2012 -s system_tb -o $@ $(RTL) $(BENCH)

build/work/.compiled: $(RTL) $(BENCH) test/interface.svh
	mkdir -p build
	test -d build/work || vlib build/work
	vlog -sv -work build/work $(RTL) $(BENCH)
	touch $@

ifeq ($(SIM),icarus)
EXE := build/system.vvp
RUN = vvp $(EXE) +CASE=$* $(if $(filter 1,$(WAVES)),+WAVES)
else ifeq ($(SIM),modelsim)
EXE := build/work/.compiled
RUN = vsim -c -t 1ps -lib build/work system_tb -l build/$*.log -wlf build/$*.wlf +CASE=$* -do '$(if $(filter 1,$(WAVES)),vcd file build/$*.vcd; vcd add -r /*;) run -all; quit -f'
else
$(error SIM must be icarus or modelsim)
endif

$(TESTS): %_tb: asm $(EXE)
	$(RUN) | tee build/$*.txt
	@grep -q 'PASS $* cycles=' build/$*.txt
	@if [[ "$(WAVES)" == 1 ]]; then $(VIEWER) build/$*.vcd test/system.gtkw; fi

.PHONY: formal netlist_tb tt_um_siliconforge_tb
tt_um_siliconforge_tb: system_tb

formal:
	mkdir -p build
	yosys -s formal/ownership.ys | tee build/formal.log
	yosys -s formal/fifo.ys | tee build/fifo-formal.log

ifeq ($(SIM),icarus)
.PHONY: generic_sim
generic_sim: asm synth
	iverilog -g2012 -s system_tb -o build/netlist.vvp build/netlist.v $(BENCH)

netlist_tb: generic_sim
else
netlist_tb: asm synth
endif
ifeq ($(SIM),modelsim)
	test -d build/generic || vlib build/generic
	vlog -sv -work build/generic build/netlist.v $(BENCH)
	vsim -c -t 1ps -lib build/generic system_tb -l build/generic.log -wlf build/generic.wlf +CASE=system -do '$(if $(filter 1,$(WAVES)),vcd file build/system.vcd; vcd add -r /*;) run -all; quit -f' | tee build/netlist.txt
else
	vvp -i build/netlist.vvp +CASE=system $(if $(filter 1,$(WAVES)),+WAVES) | tee build/netlist.txt
endif
	@grep -q 'PASS system cycles=' build/netlist.txt
	@if [[ "$(WAVES)" == 1 ]]; then $(VIEWER) build/system.vcd test/system.gtkw; fi

# Compare only bench output, excluding the simulator's source line at $finish.
.PHONY: handoff netlist-interface
ifeq ($(SIM),icarus)
netlist-interface: generic_sim
	vvp -i build/netlist.vvp +CASE=interface | tee build/netlist-interface.txt
	@grep -q '^PASS interface cycles=' build/netlist-interface.txt

handoff: WAVES=0
handoff: verify netlist_tb netlist-interface
	diff -u <(sed -n '1,/^PASS system/p' build/system.txt) <(sed -n '1,/^PASS system/p' build/netlist.txt)
	diff -u <(sed -n '1,/^PASS interface/p' build/interface.txt) <(sed -n '1,/^PASS interface/p' build/netlist-interface.txt)
	@echo 'PASS handoff: both RTL and generic netlist transcripts match'
else
handoff netlist-interface:
	$(error Use SIM=icarus for this target)
endif
