# MADELINE Processor

MADELINE (Modified ADEL with Integrated memory and New Encodings) extends the [ADEL processor](https://github.com/adelsonchua/adel_processor). It keeps ADEL’s 16-bit instructions, 8-bit datapath, and four registers. Students can follow a program from assembly to machine code and see how the hardware executes each instruction in one clock cycle.

- **Register-register branches** compare two registers directly. Separate branch forms compare a register with zero.
- **Revised ALU operations** support bit toggling, parity calculations, and unsigned division by powers of two with the same two-bit opcode field.
- **Byte loads and stores** access 256 bytes of data memory using either a register plus an offset or an absolute address.
- **Function calls and returns** use `JAL`, `JALR`, and `JR`. The programmer chooses which register holds the return address.
- **Pseudoinstructions** let the programmer write operations such as `SUB`, `AND`, `MULI`, and `MIN`. The assembler expands each operation into instructions the hardware can execute.

From a local copy of this repository, open the [processor simulator](madeline-simulator.html) in a browser and choose **File → New Assembly**. Paste a program into **Assembly** and select **Step** to execute one machine word. To follow the hardware changes from ADEL to MADELINE, open the [datapath explorer](madeline_datapath_explorer.html).

---

## Architecture at a Glance

| Property | MADELINE |
| --- | --- |
| Instruction width | 16 bits |
| Data width | 8 bits |
| General-purpose registers | Four writable registers, `R0`–`R3` |
| Program counter (PC) | 8 bits, addresses instruction words |
| Instruction memory | 256 × 16-bit words |
| Data memory | 256 × 8-bit bytes, separate from instruction memory |
| Native ALU operations | Add, exclusive OR, NAND, logical shift right |
| Branch conditions | Equal, unequal, signed less than, signed greater than |
| Execution | One machine instruction per clock cycle |
| Reset | Active-low asynchronous reset clears the PC and all four registers |

`R0` can hold any byte. Arithmetic results, data addresses, and the PC wrap modulo 256. A sequential instruction advances the PC by one word.

---

## Instruction Set Architecture

### 16-bit instruction format

| Field | `W` | `OPC` | `RS` | `DEST` | `SRC1` | `CONST` |
| --- | --- | --- | --- | --- | --- | --- |
| Bits | 15 | 14–13 | 12 | 11–10 | 9–8 | 7–0 |

The register encoding is `00` for `R0`, `01` for `R1`, `10` for `R2`, and `11` for `R3`. MADELINE reuses the same fields for different instruction classes.

| `W` | `RS` | Additional selector | Instruction class |
| --- | --- | --- | --- |
| 1 | 0 | Any `CONST` | ALU with an 8-bit immediate |
| 1 | 1 | `CONST[7] = 0` | ALU with a second register selected by `CONST[1:0]` |
| 1 | 1 | `CONST[7] = 1` | Load or store a byte |
| 0 | 1 | Any `DEST` | Branch comparing `R[SRC1]` with `R[DEST]` |
| 0 | 0 | `DEST = 00` | Branch comparing `R[SRC1]` with zero |
| 0 | 0 | `DEST = 01`, `10`, or `11` | `JAL`, `JR`, or `JALR`, respectively |

### ALU instructions

MADELINE keeps ADEL’s two-bit ALU opcode and its adder. It reassigns the other three opcodes to cover more algorithms. Each MADELINE operation has a register form and an immediate form, with the destination register first.

| `OPC` | ADEL operation | MADELINE register form | MADELINE immediate form | MADELINE operation |
| --- | --- | --- | --- | --- |
| `00` | `ADD` | `ADD Rd, Ra, Rb` | `ADDI Rd, Ra, imm` | Add the operands and keep the low eight bits |
| `01` | `SUB` | `XOR Rd, Ra, Rb` | `XORI Rd, Ra, imm` | Bitwise exclusive OR |
| `10` | `AND` | `NAND Rd, Ra, Rb` | `NANDI Rd, Ra, imm` | Bitwise AND followed by inversion |
| `11` | `OR` | `SRL Rd, Ra, Rb` | `SRLI Rd, Ra, imm` | Shift `Ra` right and fill with zeros |

`XOR` toggles selected bits and can combine bits to compute parity. `NAND` can build any Boolean function, starting with inversion when both inputs are the same. A logical right shift by three divides an unsigned byte by eight and discards the remainder. The adder also provides a one-bit left shift by adding a register to itself. The assembler uses these operations to implement `SUB`, `AND`, and `OR` as pseudoinstructions.

For an immediate operand, the assembler accepts decimal values from −128 to 255 and byte patterns such as `0xF0` or `0b11110000`.

The core and both simulators use only the low three bits of the shift count. `SRL` takes these bits from `Rb`, and `SRLI` takes them from `imm`. A count of 8 shifts by zero places. A count of 9 shifts by one place, so `0x81` becomes `0x40`.

### Branch instructions

| `OPC` | Compare two registers | Compare with zero | Branch when |
| --- | --- | --- | --- |
| `00` | `BEQ Ra, Rb, target` | `BEQZ Ra, target` | Equal |
| `01` | `BNE Ra, Rb, target` | `BNEZ Ra, target` | Unequal |
| `10` | `BLT Ra, Rb, target` | `BLTZ Ra, target` | First operand is smaller (signed) |
| `11` | `BGT Ra, Rb, target` | `BGTZ Ra, target` | First operand is larger (signed) |

Each form occupies one word. A taken branch adds a signed 8-bit displacement to the address of the **branch instruction itself**. A false condition advances to `PC + 1`. The assembler accepts a label or a numeric displacement. It also accepts ADEL’s two-operand spelling, such as `BNE R2, target`, for a comparison with zero.

For example, `BLT R1, R2, -2` assembles to `0x59FE`. The second comparison register occupies `DEST`, which leaves the entire low byte available for the displacement.

```text
 W   OPC   RS   DEST   SRC1     CONST
 0    10    1    10     01     11111110
                  R2     R1        -2
```

At PC `0x10`, this instruction branches to `0x0E` when `R1 = 0xFF` and `R2 = 0x01`, because −1 is less than 1.

### Data memory instructions

`LD` copies one byte from memory into a register. `ST` copies one byte from a register into memory. Both instructions take the data register first.

| `OPC` | Syntax | Operation |
| --- | --- | --- |
| `00` | `LD Rd, offset(Rbase)` | `Rd ← memory[Rbase + offset]` |
| `01` | `ST Rs, offset(Rbase)` | `memory[Rbase + offset] ← Rs` |
| `10` | `LD Rd, address` | `Rd ← memory[address]` |
| `11` | `ST Rs, address` | `memory[address] ← Rs` |

For register-plus-offset addressing, `SRC1` selects the base register and `CONST[6:0]` holds a signed offset from −64 to 63. If `R1` holds `0x40`, `LD R2, -1(R1)` reads the byte at `0x3F`.

For absolute addressing, `SRC1[0]` supplies address bit 7 and `CONST[6:0]` supplies bits 6–0. The full range `0x00`–`0xFF` is available even though `CONST[7]` identifies the instruction as a memory operation.

### Function calls and returns

| Instruction | Next PC | Return address |
| --- | --- | --- |
| `JAL Rlink, target` | Current PC + signed displacement to `target` | Write `PC + 1` to `Rlink` |
| `JALR Rlink, Rbase [, offset]` | Original `Rbase` + signed offset | Write `PC + 1` to `Rlink` |
| `JR Rbase [, offset]` | `Rbase` + signed offset | Preserve all registers |

`JAL` accepts a label or a signed 8-bit displacement, just like a branch. `JALR` and `JR` accept a numeric signed 8-bit offset that defaults to zero. For `JAL` and `JALR`, `OPC` selects the link register.

For example, `JAL R3, larger` calls `larger`, and `JR R3` returns to the instruction after the call. `JALR` can also read and write the same register. At PC `0x10`, `JALR R2, R2, 2` with `R2 = 0x40` jumps to `0x42` and leaves `0x11` in `R2`.

---

## Pseudoinstructions

The simulator’s assembler supports 54 pseudoinstructions. For example, `AND R0, R1, R2` takes two words and two cycles. The first `NAND` computes the complement of the desired result, and the second inverts it.

```asm
NAND R0, R1, R2
NAND R0, R0, R0
```

| Group | Mnemonics |
| --- | --- |
| Data movement | `MOV`, `CLR`, `SET`, `LI`, `NOP` |
| Arithmetic | `INC`, `DEC`, `NEG`, `DOUBLE`, `SUB`, `RSUB`, `SUBI`, `RSUBI`, `ABS`, `MULI`, `DIVUI`, `REMUI` |
| Boolean logic | `NOT`, `AND`, `OR`, `NOR`, `XNOR`, `ANDN`, `ORN`, `ANDI`, `ORI`, `NORI`, `XNORI`, `ANDNI`, `ORNI` |
| Shifts and rotates | `SLLI`, `SRAI`, `ROLI`, `RORI` |
| Bits and masks | `BSETI`, `BCLRI`, `BINVI`, `BEXTI`, `BEXT`, `MASKSET`, `MASKCLR`, `MASKINV`, `MASKEXT` |
| Comparisons | `MIN`, `MAX`, `SLT`, `SLTI`, `SGT`, `SGTI`, `SEQ`, `SEQI`, `SNE`, `SNEI` |
| Control flow | `J` |

An expansion can depend on the operands. `LI R1, 0` takes one word, while `LI R1, 5` clears `R1` and adds 5 in a second word. `DIVUI` and `REMUI` take power-of-two divisors from 1 to 128. For `MULI` with the same source and destination register, the factor must be zero or a positive or negative power of two modulo 256.

Labels refer to machine-word addresses after expansion. In the simulator, **Machine code** shows the words emitted for each source line. **Help → Supported instruction set → Pseudoinstructions** gives the syntax and expansion for each mnemonic.

## Worked Example

This program stores −3 and 5 at consecutive addresses. The `larger` routine reads both bytes using `R0` as a base and returns the larger signed value in `R1`.

```asm
        LI   R0, 0x20       # Base address of the pair
        LI   R1, -3
        ST   R1, 0x20
        LI   R1, 5
        ST   R1, 0x21
        JAL  R3, larger     # Save the return address in R3
        ST   R1, 0x22       # Store the result after the call returns
done:   J    done

larger: LD   R1, 0(R0)
        LD   R2, 1(R0)
        BGT  R1, R2, back   # Keep R1 if it already holds the larger byte
        MOV  R1, R2
back:   JR   R3
```

When execution reaches `done`, open **Data memory**. Addresses `0x20`, `0x21`, and `0x22` contain `0xFD`, `0x05`, and `0x05`. Change −3 to 7 and step through the call again. This time `BGT` skips the `MOV`, and the result is `0x07`.

---

## Hardware Implementation

The [SystemVerilog core](madeline.sv) exposes the 8-bit `pc` output and the 16-bit `inst` input. Connect `pc` to an external instruction ROM and feed the selected word back through `inst`. The core contains the four registers and a 256-byte data RAM.

During a cycle, the datapath reads the operands and computes the result, effective address, or branch target. The rising edge updates the PC and commits any register or memory write. A load writes the selected memory byte into `DEST`. A call routes `PC + 1` to the register selected by `OPC`. Reset clears the PC and registers and preserves data RAM. The simulator initializes RAM to zero when it assembles a program.

## Simulated I/O

The ADEL simulator uses **register-mapped I/O**. An input device supplies bits of a selected register, and an output device observes bits of that register. MADELINE’s simulator uses **memory-mapped I/O**. Each attached device occupies one byte address in the data address space. A program uses `LD` to sample a port and `ST` to write to it. Unmapped addresses access RAM.

The address selects the device, so any of the four registers can carry an input sample or an output value. For example, with an LED bank at `0xF0`, `ST R2, 0xF0` sets the LEDs. The program can then reuse `R2` for arithmetic, and the LEDs hold their pattern until the next store to that port.

Both memory addressing modes work with devices. To try register-plus-offset addressing, choose **View → I/O configuration → Free play**. Assign the eight pushbuttons to `0xF0` and the LED bank to `0xF1`, then run this polling loop.

```asm
        LI R0, 0xF0      # Base address of the two ports
poll:   LD R1, 0(R0)     # Sample the buttons at 0xF0
        ST R1, 1(R0)     # Display the sample on the LEDs at 0xF1
        J  poll
```

Hold a button to light its corresponding LED. If you move the devices to another pair of consecutive addresses, change only the base address in `LI`. **File → Load Templates** includes examples for the selected devices, from switches and displays to motors, SPI flash, and an I²C sensor.

## Design Scope

MADELINE leaves calling conventions to the program. A leaf routine can keep its return address in a register. A routine that reuses the same link register for a nested call must save its incoming return address first. A program can reserve another register as a stack pointer and use ordinary loads and stores to manage a stack in data memory.
