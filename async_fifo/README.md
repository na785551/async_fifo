# Asynchronous FIFO – Complete Project

## 1. Selected configuration
- DATA_WIDTH = 8 bits
- ADDR_WIDTH = 3 bits
- DEPTH = 2^3 = 8 entries
- Pointer width = ADDR_WIDTH + 1 = 4 bits
- Write clock period = 10 ns
- Read clock period = 17 ns
- Active-low, independent resets
- Combinational read output; `rdata` is forced to zero while `rempty=1`

## 2. Folder structure
```text
async_fifo/
├── rtl/async_fifo.sv
├── tb/tb_async_fifo.sv
├── sim/Makefile
├── sim/logs/
└── docs/design_diagram.pdf
```

## 3. Design operation
1. `winc && !wfull` accepts a write on `wclk`.
2. `rinc && !rempty` accepts a read on `rclk`.
3. Binary pointers address the memory and include one extra MSB.
4. Gray pointers are generated from binary pointers using `(binary >> 1) ^ binary`.
5. Only Gray pointers cross clock domains.
6. Each crossing uses two flip-flops.
7. `wfull` is generated in the write domain by comparing the next write Gray pointer against the synchronized read Gray pointer with its two most-significant bits inverted.
8. `rempty` is generated in the read domain by comparing the next read Gray pointer against the synchronized write Gray pointer.

The two-flop synchronizers reduce the probability of metastability propagating into the receiving domain. They do not make physical metastability mathematically impossible.

## 4. Depth-8 pointer example
Pointers are 4 bits wide because ADDR_WIDTH=3 and there is one extra MSB.

| Condition | Read binary | Write binary | Read Gray | Write Gray |
|---|---:|---:|---:|---:|
| Empty | 0000 | 0000 | 0000 | 0000 |
| Half full (4 writes, no reads) | 0000 | 0100 | 0000 | 0110 |
| Full (8 writes, no reads) | 0000 | 1000 | 0000 | 1100 |

At full, the synchronized read Gray pointer is 0000. Inverting its two most-significant bits gives 1100, which matches the next write Gray pointer at the full boundary.

## 5. Simulation with Icarus Verilog
Install Icarus Verilog and GNU Make, then:

```bash
cd async_fifo/sim
make
```

The transcript is saved to `sim/logs/simulation.log`.

If your simulator does not support `tee`, run:
```bash
iverilog -g2012 -s tb_async_fifo -o async_fifo_sim ../rtl/async_fifo.sv ../tb/tb_async_fifo.sv
vvp async_fifo_sim
```

## 6. Clock-ratio experiments
The testbench clock half-periods are parameters:
- Default: WCLK_HALF=5.0, RCLK_HALF=8.5 (10 ns and 17 ns periods)
- Fast write / slow read: WCLK_HALF=2.5, RCLK_HALF=10.0
- Slow write / fast read: WCLK_HALF=10.0, RCLK_HALF=2.5
- Near equal: WCLK_HALF=5.0, RCLK_HALF=5.5

For example:
```bash
iverilog -g2012 -Ptb_async_fifo.WCLK_HALF=2.5 -Ptb_async_fifo.RCLK_HALF=10.0 \
  -s tb_async_fifo -o async_fifo_sim ../rtl/async_fifo.sv ../tb/tb_async_fifo.sv
vvp async_fifo_sim
```

## 7. Important implementation notes
- `ADDR_WIDTH` must be at least 2 for the standard two-MSB full comparison used here.
- The memory is not reset; resetting a FIFO normally resets its control state, not every storage bit. `rdata` is masked to zero when empty.
- This is a synthesizable RTL teaching implementation. For FPGA/ASIC sign-off, use the target vendor's recommended dual-clock memory inference and CDC constraints, and run CDC analysis.
- The testbench is intended as a simple educational self-checking test. Review simulator compatibility and run it in your selected simulator before submission.


