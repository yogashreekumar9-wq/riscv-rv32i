# RV32I Single-Cycle CPU

A single-cycle RISC-V processor implementing the full **RV32I** base integer
instruction set, written in plain Verilog-2005 and verified in simulation with
Icarus Verilog.

Every instruction completes in one clock cycle. The design is split into small,
self-contained modules so that each piece (ALU, decoder, register file, …) can
be read and understood on its own.

## Features

- All 37 RV32I computational, memory and control-flow instructions
- `FENCE` (no-op), `ECALL` / `EBREAK` (halt the simulation)
- Illegal-instruction detection: an illegal instruction never changes state
- Byte, halfword and word loads/stores with sign and zero extension
- Self-checking test programs, run with a single `make test`
- A small Python assembler, so no RISC-V GCC toolchain is required
- Instruction trace and VCD waveform dumps for debugging
- **A 4x4 int8 systolic-array matrix-multiply accelerator**, driven by custom
  RISC-V instructions, plus a benchmark that measures its speedup and its FPGA
  cost (see below)

## Datapath

```mermaid
flowchart LR
    PC[PC] --> IMEM[Instruction<br/>memory]
    IMEM --> DEC[Decoder]
    IMEM --> IMM[Imm gen]
    IMEM --> RF[Register file]
    RF -- rs1 --> AMUX{{A mux}}
    PC --> AMUX
    RF -- rs2 --> BMUX{{B mux}}
    IMM --> BMUX
    AMUX --> ALU[ALU]
    BMUX --> ALU
    RF --> BR[Branch unit]
    ALU -- address --> LSU[Load/store unit]
    RF -- rs2 --> LSU
    LSU <--> DMEM[Data memory]
    ALU --> WB{{WB mux}}
    LSU --> WB
    PC -- PC+4 --> WB
    WB --> RF
    BR --> NPC{{Next PC}}
    ALU -- JALR target --> NPC
    IMM -- PC+imm --> NPC
    NPC --> PC
    DEC -. control .-> AMUX & BMUX & ALU & LSU & WB & NPC
```

Only three things update on the clock edge: the **PC**, the **register file**
and the **data memory**. Everything else is combinational.

## Repository layout

```
.
├── rtl/                    Synthesizable design
│   ├── riscv_defs.vh       Opcode and control-signal encodings
│   ├── riscv_core.v        Core datapath (fetch → decode → execute → mem → WB)
│   ├── decoder.v           Main control unit
│   ├── alu.v               Arithmetic / logic unit
│   ├── regfile.v           32 × 32-bit register file, x0 hardwired to 0
│   ├── imm_gen.v           Immediate generation for I/S/B/U/J formats
│   ├── branch_unit.v       Branch condition evaluation
│   ├── load_store_unit.v   Byte/halfword lane steering and extension
│   ├── sa_accel.v          Systolic array: buffers, controller, 4x4 PE grid
│   ├── sa_pe.v             One processing element (8x8 multiply, 32-bit accumulate)
│   ├── imem.v              Instruction memory (simulation model)
│   ├── dmem.v              Data memory (simulation model)
│   └── riscv_top.v         Core + memories
├── tb/
│   └── tb_riscv.v          Testbench: runs a program, reports pass/fail
├── sw/                     Test programs (RISC-V assembly)
│   ├── test_alu.S
│   ├── test_mem.S
│   ├── test_branch.S
│   ├── test_sort.S         Bubble sort + Fibonacci
│   ├── test_sa.S           Directed test of the sa.* instructions
│   └── bench/              Matmul benchmark: head/tail + 4 kernels
├── tools/
│   ├── asm.py              Minimal RV32I assembler → hex (+ mul, sa.*)
│   └── bench.py            Builds and runs the benchmark, Python golden model
├── fpga/                   Tang Nano 9K top, pin constraints, build script
└── Makefile
```



### Run the tests

```bash
make test
```

```
test_alu       PASS  (119 cycles)
test_branch    PASS  (68 cycles)
test_mem       PASS  (70 cycles)
test_sa        PASS  (195 cycles)
test_sort      PASS  (479 cycles)
```

### Debugging a program

```bash
make trace T=test_branch   # print every executed instruction
make wave  T=test_branch   # dump build/wave.vcd, then: gtkwave build/wave.vcd
```

Trace output shows the PC, instruction and any register or memory write:

```
     0  pc=00000000  instr=00100193  x3 <= 00000001
     1  pc=00000004  instr=00500293  x5 <= 00000005
     2  pc=00000008  instr=00500313  x6 <= 00000005
     3  pc=0000000c  instr=00628463
     4  pc=00000014  instr=00200193  x3 <= 00000002
```

## Systolic-array accelerator

A 4x4 output-stationary systolic array (16 int8 multiply-accumulate units with
32-bit accumulators) sits inside the core's execute stage and is driven by five
new instructions in RISC-V's reserved **custom-0** opcode space (`0001011`):

| Instruction | Encoding (R-type, opcode 0001011) | Effect |
|---|---|---|
| `sa.wa rs1, r`  | funct3=000, rs2 field = r | row r of A ← rs1 (4 packed int8) |
| `sa.wb rs1, c`  | funct3=001, rs2 field = c | column c of B ← rs1 (4 packed int8) |
| `sa.run`        | funct3=010 | C = A × B (10 cycles) |
| `sa.acc`        | funct3=011 | C += A × B (for tiling over K) |
| `sa.rd rd, n`   | funct3=100, rs2 field = n | rd ← C[n/4][n%4] |

While the array computes, ordinary instructions keep executing; only another
`sa.*` instruction stalls until the array is done. Larger matrices are tiled
into 4x4 blocks in software (`sw/bench/mm_sa.S`). The core also gained `mul`
(from the M extension) so the accelerator can be compared against a core
that has a hardware multiplier, not only against software multiplication.
Both extensions are parameters (`ENABLE_MUL`, `ENABLE_SA`) and can be turned off.

### Speedup (cycles, `make bench`)

C = A × B for random int8 N×N matrices; every result is checked against a
Python golden model. Cycles are counted only around the matmul kernel.

| N | RV32I (software multiply) | RV32I + `mul` | Systolic array | Speedup vs `mul` | Speedup vs software |
|---|---:|---:|---:|---:|---:|
| 4  |   9,174 |    617 |    80 |  7.7× | 115× |
| 8  |  56,270 |  4,205 |   382 | 11.0× | 147× |
| 16 | 520,918 | 31,061 | 2,158 | 14.4× | 241× |

The software-multiply baseline uses the same shift-and-add `__mulsi3` routine
that GCC's libgcc links in for `-march=rv32i`. The fair comparison is the `mul`
column.

### Cost on the Tang Nano 9K (GW1NR-9, `make fpga`)

Whole design (core + memories), after place-and-route with Yosys 0.71 and
nextpnr-himbaechel. Max clock is the range over three placement seeds.

| Configuration | LUT4 | DFF | 9×9 DSP | 36×36 DSP | Max clock |
|---|---:|---:|---:|---:|---|
| RV32I            | 3,189 |   504 |  0 | 0 | 35.7–36.6 MHz |
| + `mul`          | 2,979 |   504 |  0 | 1 | 35.7–37.8 MHz |
| + systolic array | 4,134 | 1,469 | 16 | 0 | 35.9–36.4 MHz |
| + both           | 4,159 | 1,469 | 16 | 1 | 40.0–41.7 MHz |

The array costs about 950 LUT4s (+30%), 965 flip-flops and 16 of the 40 9×9
multipliers, and no measurable clock speed: the critical path is still the
single-cycle core's fetch → decode → ALU → data-memory → next-PC path, while
each PE's multiply-accumulate is a short register-to-register path.

### What limits the speedup

At N = 16 the array is busy for only 640 of the 2,158 kernel cycles. The rest
is data movement: every 64 MACs need 8 loads and 8 `sa.wa/sa.wb` to feed the
array, and every finished tile needs 16 `sa.rd` + 16 stores to drain it. The
32-bit register interface, not the multipliers, is the bottleneck. Reordering
the loads to overlap with the array's computation (`mm_sa.S` vs
`mm_sa_naive.S`) already removes 256 stall cycles (−11%). The next steps would
be a wider interface or letting the array read memory directly (DMA), and
double-buffering the operand registers.

## Writing your own programs

Drop a `.S` file into `sw/` and `make test` will pick it up automatically.

The assembler supports every RV32I instruction, labels, `#` comments and the
common pseudo-instructions: `nop li mv not neg seqz snez j jr ret call beqz bnez
bltz bgez blez bgtz bgt ble bgtu bleu`.

```bash
python3 tools/asm.py sw/myprog.S -o build/myprog.hex -l   # -l prints a listing
```

**Test convention:** a program ends with `ecall`. The testbench then reads
`a0` (x10): `0` means pass, any other value is reported as the number of the
failing check. The included tests keep the current check number in `gp` and
copy it into `a0` on failure:

```asm
    li   gp, 1          # check #1
    li   t0, 5
    addi t1, t0, 7
    li   t2, 12
    bne  t1, t2, fail

pass:
    li   a0, 0
    ecall
fail:
    mv   a0, gp
    ecall
```

## Memory map

Instruction and data memories are separate (Harvard architecture), each 4 KB
and both starting at address `0x0000_0000`. The PC resets to `0x0000_0000`.

## Supported instructions

| Type | Instructions |
|------|--------------|
| R    | `add sub sll slt sltu xor srl sra or and` |
| I    | `addi slti sltiu xori ori andi slli srli srai` |
| Load | `lb lh lw lbu lhu` |
| Store| `sb sh sw` |
| Branch | `beq bne blt bge bltu bgeu` |
| Jump | `jal jalr` |
| Upper| `lui auipc` |
| System | `fence` (no-op), `ecall` / `ebreak` (halt) |
| M (optional) | `mul` |
| Custom-0 (optional) | `sa.wa sa.wb sa.run sa.acc sa.rd` |

## Limitations

- No CSRs, interrupts or exceptions: `ECALL`/`EBREAK` stop the simulation
  instead of trapping.
- Misaligned loads and stores are not detected.
- The memories are simulation models; they are not written for FPGA
  block-RAM inference.

## Roadmap

- [ ] 5-stage pipeline with forwarding and hazard detection
- [x] `mul` from the M extension (divide not yet)
- [x] Custom-instruction systolic-array accelerator
- [ ] DMA / wider interface for the accelerator
- [ ] Zicsr and machine-mode traps
- [ ] Run the official [riscv-tests](https://github.com/riscv-software-src/riscv-tests) suite
