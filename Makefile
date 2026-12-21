SHELL := /bin/bash
.SHELLFLAGS := -eu -o pipefail -c
WAVES ?= 1
SIM ?= icarus
VIEWER ?= gtkwave
RTL := src/byte_fifo.v src/program_store.v src/engine.v src/host_serial.v src/launch_control.v src/pin_router.v src/project.v
BENCH := test/system_tb.sv
CASES := system engine extra spi i2c uart loader adverse
TESTS := $(addsuffix _tb,$(CASES))
.DEFAULT_GOAL := test
.PHONY: test asm lint synth $(TESTS)
test: WAVES=0
test: unit system_tb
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

build/system.vvp: $(RTL) $(BENCH)
	mkdir -p build
	iverilog -g2012 -s system_tb -o $@ $^

build/work/.compiled: $(RTL) $(BENCH)
	mkdir -p build
	test -d build/work || vlib build/work
	vlog -sv -work build/work $^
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

netlist_tb: asm synth
ifeq ($(SIM),modelsim)
	test -d build/generic || vlib build/generic
	vlog -sv -work build/generic build/netlist.v $(BENCH)
	vsim -c -t 1ps -lib build/generic system_tb -l build/generic.log -wlf build/generic.wlf +CASE=system -do '$(if $(filter 1,$(WAVES)),vcd file build/system.vcd; vcd add -r /*;) run -all; quit -f' | tee build/netlist.txt
else
	iverilog -g2012 -s system_tb -o build/netlist.vvp build/netlist.v $(BENCH)
	vvp -i build/netlist.vvp +CASE=system $(if $(filter 1,$(WAVES)),+WAVES) | tee build/netlist.txt
endif
	@grep -q 'PASS system cycles=' build/netlist.txt
	@if [[ "$(WAVES)" == 1 ]]; then $(VIEWER) build/system.vcd test/system.gtkw; fi
