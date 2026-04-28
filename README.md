# RV32I_P3070

This folder is a self-contained RV32I conversion of the course P3070 CPU project.
The original P3070 files outside this directory are intentionally left unchanged.

## Scope

- RV32I base integer instructions only.
- No compressed, multiply/divide, atomic, privileged CSR, interrupt, or pipeline support.
- `FENCE` is treated as a NOP.
- `ECALL` and `EBREAK` halt the simulation.
- Misaligned instruction or data access halts as a trap in this first version.
- P3070 custom behavior is preserved only as course-style structure and debug visibility.

## Structure

- `rtl/rv32i_pkg.sv`: shared constants, opcodes, enums, immediates, and control bundle.
- `rtl/controlpath.sv`: fetch/execute/halt FSM and RV32I decode.
- `rtl/datapath.sv`: PC, register file, ALU inputs, branch/jump, memory formatting, writeback.
- `rtl/regfile.sv`: 32 x 32-bit integer register file with hardwired `x0`.
- `rtl/alu.sv`: RV32I combinational ALU.
- `rtl/rv32i_top.sv`: top-level core and memory interface.
- `sim/tb_rv32i.sv`: byte-addressed little-endian memory model and checks.
- `asm/smoke_test.s`: first RV32I smoke test.
- `asm/smoke_test.hex`: byte-oriented little-endian memory image for the smoke test.

## Run

From ModelSim, run:

```tcl
do RV32I_P3070/sim/run_rv32i.do
```

The smoke test executes:

```asm
addi x2, x0, 42
addi x1, x0, 16
add  x2, x2, x1
ebreak
```

Expected final state:

- `x1 = 0x00000010`
- `x2 = 0x0000003a`
- `x3 = 0x00000000`
- `x0 = 0x00000000`
- halted by `EBREAK`

The additional memory/sign-extension test can be run by setting script variables before invoking the same `.do` file:

```tcl
set HEX_FILE RV32I_P3070/asm/directed_mem_test.hex
set EXPECT_X1 ffffffff
set EXPECT_X2 ffffffff
set EXPECT_X3 000000ff
do RV32I_P3070/simulation/modelsim/run_rv32i.do
```

## Architecture Overview

This CPU is a small RV32I core. "RV32I" means:

- `RV`: RISC-V.
- `32`: the integer registers and main datapath are 32 bits wide.
- `I`: the base integer instruction set.

The core is intentionally simple. It is not pipelined, so it works on one instruction at a time. The control FSM has three states:

| State | Meaning |
| --- | --- |
| `FETCH` | Use the current PC as the memory address and read the next 32-bit instruction. |
| `EXECUTE` | Decode the instruction, run the datapath operation, update registers/memory/PC if needed. |
| `HALT` | Stop after `ECALL`, `EBREAK`, an illegal instruction, or a misaligned access trap. |

At a high level, each instruction follows this path:

1. The program counter (`PC`) gives the address of the next instruction.
2. The memory model returns the instruction bits.
3. `controlpath.sv` decodes the instruction and produces control signals.
4. `datapath.sv` reads registers, selects ALU inputs, computes results, handles branches/jumps, and formats memory data.
5. The PC, register file, or data memory is updated.

The main module connection is:

```text
rv32i_top
  |
  +-- controlpath
  |     - FSM: FETCH, EXECUTE, HALT
  |     - instruction decode
  |     - immediate generation
  |     - control signal generation
  |
  +-- datapath
        |
        +-- regfile
        +-- alu
        +-- PC update logic
        +-- load/store formatting logic

External testbench memory supplies instructions and data through the top-level memory interface.
```

The design uses one memory interface for both instruction fetches and data accesses. During `FETCH`, `rv32i_top.sv` sends the PC to memory. During `EXECUTE`, load/store instructions use the ALU result as the memory address.

## RV32I Instructions and Control

Every RV32I instruction is 32 bits. The instruction fields tell the CPU what operation to do and which registers or immediate values to use.

Common fields:

| Field | Meaning |
| --- | --- |
| `opcode` | Main instruction type, such as load, store, branch, ALU operation, or jump. |
| `rd` | Destination register to write. |
| `rs1` | First source register to read. |
| `rs2` | Second source register to read. |
| `funct3` | Smaller operation selector inside one opcode group. |
| `funct7` | Extra operation selector, often used to distinguish operations like `ADD` and `SUB`. |
| `immediate` | Constant value encoded inside the instruction. |

RV32I uses several instruction formats:

| Format | Used by | Important idea |
| --- | --- | --- |
| R-type | `ADD`, `SUB`, `AND`, `OR`, shifts, comparisons | Reads `rs1` and `rs2`, writes `rd`. |
| I-type | `ADDI`, loads, `JALR` | Reads `rs1`, uses a sign-extended immediate, writes `rd` for ALU/load/jump results. |
| S-type | stores | Reads `rs1` as the base address and `rs2` as store data. |
| B-type | branches | Reads `rs1` and `rs2`, uses an immediate as the branch offset. |
| U-type | `LUI`, `AUIPC` | Uses a large upper immediate. |
| J-type | `JAL` | Uses a jump offset and writes the return address to `rd`. |

`rv32i_pkg.sv` contains helper functions such as `imm_i`, `imm_s`, `imm_b`, `imm_u`, and `imm_j`. These rebuild the immediate value from the instruction bits and sign-extend it when needed.

The decoded instruction becomes a `control_signals_t` bundle. Important control signals include:

| Signal | What it controls |
| --- | --- |
| `reg_write` | Enables writing `writeback_data` into register `rd`. |
| `mem_read` | Enables a data-memory read for load instructions. |
| `mem_write` | Enables a data-memory write for store instructions. |
| `pc_write` | Allows the PC to advance or jump to a new target. |
| `jump` | Marks `JAL` or `JALR` as a jump instruction. |
| `jalr` | Selects the special `JALR` target calculation, `(rs1 + imm) & ~1`. |
| `branch` | Selects which branch comparison to use, such as `BEQ` or `BLT`. |
| `alu_src_a` | Selects the ALU A input: register `rs1`, PC, or zero. |
| `alu_src_b` | Selects the ALU B input: register `rs2`, immediate, or 4. |
| `alu_op` | Selects the ALU operation, such as add, subtract, shift, or compare. |
| `wb_src` | Selects what gets written back: ALU result, memory data, `PC + 4`, or immediate. |
| `mem_size` | Selects byte, halfword, or word memory access. |
| `mem_unsigned` | Selects zero extension instead of sign extension for unsigned loads. |
| `illegal` | Marks an unsupported or invalid instruction encoding. |
| `halt` | Stops the CPU in the `HALT` state. |

## Datapath Operation by Instruction Type

### Register ALU Instructions

Register ALU instructions use the R-type format. Examples are `ADD`, `SUB`, `AND`, `OR`, `XOR`, `SLL`, `SRL`, `SRA`, `SLT`, and `SLTU`.

For an instruction such as:

```asm
add x2, x2, x1
```

the datapath reads `x2` and `x1`, sends both values to the ALU, and writes the ALU result back to `x2`.

`funct3` and `funct7` choose the exact ALU operation. For example, `ADD` and `SUB` share the same opcode and `funct3`, but use different `funct7` values.

### Immediate ALU Instructions

Immediate instructions use one register and one constant from the instruction. Examples are `ADDI`, `SLTI`, `SLTIU`, `XORI`, `ORI`, `ANDI`, `SLLI`, `SRLI`, and `SRAI`.

For:

```asm
addi x2, x0, 42
```

the datapath reads `x0`, uses the immediate value `42` as the second ALU input, adds them, and writes the result to `x2`. Since `x0` is always zero, this is a simple way to load a small constant.

Shift-immediate instructions are a little special. They use only the low 5 bits of the immediate as the shift amount, because a 32-bit value only needs shift amounts from 0 to 31.

### Load and Store Instructions

Loads and stores calculate a memory address with:

```text
address = rs1 + immediate
```

For a store such as:

```asm
sw x1, 0(x10)
```

the ALU computes `x10 + 0`. The data from `x1` is sent to memory. The byte write strobes (`mem_wstrb`) select which bytes are written.

For a load such as:

```asm
lb x2, 0(x10)
lbu x3, 0(x10)
```

the ALU computes the address, memory returns a 32-bit aligned word, and the datapath selects the requested byte or halfword from that word.

Signed loads sign-extend the loaded value:

- `LB` extends bit 7 into bits 31:8.
- `LH` extends bit 15 into bits 31:16.

Unsigned loads zero-extend the loaded value:

- `LBU` fills bits 31:8 with zero.
- `LHU` fills bits 31:16 with zero.

The `directed_mem_test.s` program demonstrates this behavior. It stores `0xffffffff`, then loads one byte as both signed and unsigned. `LB` gives `0xffffffff`, while `LBU` gives `0x000000ff`.

### Branch and Jump Instructions

Branches compare two registers and may change the PC. Supported branches are `BEQ`, `BNE`, `BLT`, `BGE`, `BLTU`, and `BGEU`.

If the branch condition is true:

```text
next PC = current PC + branch immediate
```

If the condition is false:

```text
next PC = current PC + 4
```

`JAL` always jumps to `PC + immediate` and writes `PC + 4` to `rd`. This writeback value is the return address.

`JALR` jumps to:

```text
(rs1 + immediate) & 0xfffffffe
```

The lowest bit is cleared because RISC-V requires the `JALR` target to have bit 0 equal to zero.

### Special and Trap Behavior

This first version has simple behavior for system and trap cases:

- `FENCE` is treated as a NOP. It advances the PC but does not change registers or memory.
- `ECALL` and `EBREAK` halt the simulation.
- Unsupported encodings set `illegal` and move the FSM to `HALT`.
- Misaligned word/halfword data accesses halt as traps.
- Misaligned instruction targets halt as traps.

## Module-by-Module Explanation

### `rtl/rv32i_pkg.sv`

This package holds shared definitions used by the rest of the core:

- Width parameters such as `XLEN`, `DATA_WIDTH`, and `ADDR_WIDTH`.
- RV32I opcode and function constants.
- Enums for ALU operations, immediate types, branch types, memory sizes, writeback sources, and FSM states.
- The packed `control_signals_t` struct.
- Immediate-building functions for I/S/B/U/J instruction formats.

Keeping these definitions in one package makes the RTL easier to read because modules can use names like `ALU_ADD`, `WB_MEM`, or `BR_BEQ` instead of raw bit values.

### `rtl/controlpath.sv`

The controlpath is the "decision maker" of the CPU.

It contains the FSM:

```text
reset -> FETCH -> EXECUTE -> FETCH -> ...
                         |
                         +-> HALT on halt, illegal instruction, or misaligned trap
```

During `FETCH`, it asserts `mem_read_fetch`, so the top level reads the instruction at the current PC.

During `EXECUTE`, it decodes `opcode`, `funct3`, and `funct7`. Then it sets the control signals that tell the datapath what to do. For example:

- `ADDI` sets `alu_src_a = ALU_A_RS1`, `alu_src_b = ALU_B_IMM`, `alu_op = ALU_ADD`, and `reg_write = 1`.
- `LW` sets `mem_read = 1`, uses the ALU for address calculation, and selects `WB_MEM` for writeback.
- `SW` sets `mem_write = 1` and uses the ALU for address calculation.
- `BEQ` selects the `BR_BEQ` branch comparison.
- `EBREAK` sets `halt = 1`.

### `rtl/datapath.sv`

The datapath is where values move and calculations happen.

It contains or controls:

- The PC register.
- Register source fields `rs1`, `rs2`, and destination field `rd`.
- The `regfile` instance.
- The `alu` instance.
- Branch comparison logic.
- Jump and branch target calculation.
- Load data sign/zero extension.
- Store data alignment and byte write strobes.
- Writeback selection.
- Misalignment trap detection.

The datapath only writes registers, memory, or PC when the instruction is valid and no trap is active. This is handled by gates such as:

```text
ctrl.reg_write && !trap_misaligned && !ctrl.illegal && !ctrl.halt
```

That prevents bad instructions from accidentally changing architectural state.

### `rtl/regfile.sv`

The register file contains 32 registers, each 32 bits wide.

Important behavior:

- Two registers can be read at the same time through `raddr1` and `raddr2`.
- One register can be written on a clock edge when `we` is high.
- Register `x0` is hardwired to zero.
- Writes to `x0` are ignored.
- Debug outputs expose `x0` through `x7`, which makes simulation easier to inspect.

### `rtl/alu.sv`

The ALU is combinational. It takes inputs `a`, `b`, and `op`, then immediately produces `result`.

Supported operations include:

- Add and subtract.
- Bitwise AND, OR, XOR.
- Logical and arithmetic shifts.
- Signed and unsigned less-than comparisons.
- Pass-through operations, although the current core mainly uses the normal arithmetic and logic operations.

The ALU also produces `z` and `n` flags, but branch decisions in this design are made directly from register values inside `datapath.sv`.

### `rtl/rv32i_top.sv`

The top-level module connects the controlpath and datapath to the external memory interface.

Its main jobs are:

- Send the PC to memory during instruction fetch.
- Send the ALU-computed address to memory during load/store execution.
- Latch the fetched instruction.
- Forward memory read data into the datapath.
- Forward store data, write enable, and byte strobes out to memory.
- Expose debug signals such as PC, selected registers, halt, illegal, and misaligned status.

This module is also where the design chooses between instruction fetch address and data access address:

```text
if fetching instruction: mem_addr = PC
else:                    mem_addr = datapath memory address
```

### `sim/tb_rv32i.sv`

The testbench provides a simple byte-addressed, little-endian memory model.

It loads a `.hex` file into memory with `$readmemh`. The memory returns 32-bit words by combining four bytes:

```text
mem_din = {memory[addr+3], memory[addr+2], memory[addr+1], memory[addr]}
```

For stores, it uses `mem_wstrb` to decide which bytes should change. This allows byte, halfword, and word stores to be tested.

At the end of simulation, the testbench checks expected register values. The default smoke test checks that:

- `x1 = 0x00000010`
- `x2 = 0x0000003a`
- `x3 = 0x00000000`
- `x0 = 0x00000000`
- the CPU halted normally
- no illegal or misaligned trap occurred

## How to Read the Smoke Test

The default program is:

```asm
addi x2, x0, 42
addi x1, x0, 16
add  x2, x2, x1
ebreak
```

Step by step:

1. `addi x2, x0, 42`: write `42` into `x2`.
2. `addi x1, x0, 16`: write `16` into `x1`.
3. `add x2, x2, x1`: add `42 + 16`, then write `58` (`0x3a`) into `x2`.
4. `ebreak`: halt the simulation.

This small test proves that instruction fetch, immediate decode, register writes, ALU addition, register-to-register ALU operation, PC update, and halt behavior are all working together.

## Current Limitations

This is a course-friendly first RV32I version, not a full production CPU. In particular:

- There is no pipeline.
- There are no interrupts or privileged CSRs.
- There is no compressed instruction support.
- There is no multiply/divide extension.
- Misaligned accesses halt instead of being repaired in hardware.
- The memory interface is simple and intended for simulation/debug use.
