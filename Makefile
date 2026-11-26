# make test            run every sw/test_*.S, print PASS/FAIL
# make bench           matmul benchmark: plain core vs systolic array
# make trace T=name    print every executed instruction of sw/name.S
# make wave  T=name    dump build/wave.vcd for GTKWave
# make fpga            synth + place-and-route all 4 configs for the Tang Nano 9K

RTL   := $(wildcard rtl/*.v)
TESTS := $(basename $(notdir $(wildcard sw/test_*.S)))

build/sim.vvp: $(RTL) rtl/riscv_defs.vh tb/tb_riscv.v | build
	iverilog -g2005 -Wall -I rtl -o $@ tb/tb_riscv.v $(RTL)

build:
	mkdir -p build

build/%.hex: sw/%.S tools/asm.py | build
	python3 tools/asm.py $< -o $@

.PHONY: test bench trace wave fpga clean
test: build/sim.vvp $(TESTS:%=build/%.hex)
	@for t in $(TESTS); do \
	    printf "%-14s " $$t; vvp -n build/sim.vvp +prog=build/$$t.hex | grep -E "PASS|FAIL"; \
	done

bench: build/sim.vvp
	python3 tools/bench.py

trace: build/sim.vvp build/$(T).hex
	vvp -n build/sim.vvp +prog=build/$(T).hex +trace

wave: build/sim.vvp build/$(T).hex
	vvp -n build/sim.vvp +prog=build/$(T).hex +vcd

fpga: build/test_sa.hex
	cp build/test_sa.hex fpga/prog.hex
	fpga/build.sh 0 0; fpga/build.sh 1 0; fpga/build.sh 0 1; fpga/build.sh 1 1
	@grep -H -E "LUT4:|DFF:|MULT9X9:|MULT36X36:|Max frequency" build/fpga/*.pnr.log

clean:
	rm -rf build
