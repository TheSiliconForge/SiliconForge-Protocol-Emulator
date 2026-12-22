#!/usr/bin/env bash
# From the repo root with M5 history available. Use the current pin peers
# against both the old and new implementations in the same simulation.
set -euo pipefail
mkdir -p build/m5
for source in engine project; do
    git show "c82110abb98c2c4531fce78f38105aae4bfce352:src/$source.v" |
        sed -E 's/\bengine\b/m5_engine/g; s/\btt_um_siliconforge\b/m5_wrapper/g' > "build/m5/$source.v"
done
make asm
iverilog -g2012 -s system_tb -DCOMPARE_M5 -o build/m5/compare.vvp \
    build/m5/{engine,project}.v src/*.v test/system_tb.sv
for suite in system interface; do
    vvp build/m5/compare.vvp "+CASE=$suite" | tee "build/m5/$suite.txt"
    grep -q "^PASS $suite cycles=" "build/m5/$suite.txt"
done
