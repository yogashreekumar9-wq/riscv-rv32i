#!/bin/sh
# Synthesize + place-and-route for the Tang Nano 9K.
# Usage: fpga/build.sh <ENABLE_MUL> <ENABLE_SA>   (run from the repo root)
# Needs yosys, nextpnr-himbaechel (gowin) and gowin_pack (Apicula).
# With YoWASP from pip, set YOSYS=yowasp-yosys NEXTPNR=yowasp-nextpnr-himbaechel-gowin.
set -e
MUL=${1:-1}; SA=${2:-1}; TAG=mul${MUL}_sa${SA}
YOSYS=${YOSYS:-yosys}; NEXTPNR=${NEXTPNR:-nextpnr-himbaechel}
mkdir -p build/fpga
cd fpga
$YOSYS -q -l ../build/fpga/$TAG.yosys.log -p "
  read_verilog -I ../rtl ../rtl/riscv_core.v ../rtl/decoder.v ../rtl/alu.v ../rtl/regfile.v
  read_verilog -I ../rtl ../rtl/imm_gen.v ../rtl/branch_unit.v ../rtl/load_store_unit.v
  read_verilog -I ../rtl ../rtl/sa_accel.v ../rtl/sa_pe.v fpga_top.v
  chparam -set ENABLE_MUL $MUL -set ENABLE_SA $SA fpga_top
  synth_gowin -top fpga_top -json ../build/fpga/$TAG.json
  tee -o ../build/fpga/$TAG.stat stat"
cd ..
$NEXTPNR --json build/fpga/$TAG.json --write build/fpga/${TAG}_pnr.json \
  --device GW1NR-LV9QN88PC6/I5 --vopt family=GW1N-9C --vopt cst=fpga/tangnano9k.cst \
  --freq 27 --report build/fpga/$TAG.report.json -l build/fpga/$TAG.pnr.log -q
# For the board:  gowin_pack -d GW1N-9C -o build/fpga/$TAG.fs build/fpga/${TAG}_pnr.json
#                 openFPGALoader -b tangnano9k build/fpga/$TAG.fs
