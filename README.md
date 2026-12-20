# SystemVerilog Class-Based Verification of a FIFO

[![SV verification](https://github.com/Kiran1249/sv-verification-fifo/actions/workflows/ci.yml/badge.svg)](https://github.com/Kiran1249/sv-verification-fifo/actions/workflows/ci.yml)
![SystemVerilog](https://img.shields.io/badge/HVL-SystemVerilog-purple)
![Simulator](https://img.shields.io/badge/sim-Verilator%205-blue)

A **layered, object-oriented SystemVerilog testbench** with the same architecture as a UVM environment (transaction, generator, driver, monitor, scoreboard, coverage, environment), used to verify a parameterized synchronous FIFO with **constrained-random stimulus**, a **reference-model scoreboard** and **functional coverage closure**. It runs on the open-source Verilator 5 simulator in CI.

## Testbench architecture

```mermaid
flowchart LR
    GEN[Generator<br/>constrained-random<br/>fifo_txn] -- mailbox --> DRV[Driver]
    DRV -- virtual interface --> DUT[(sync_fifo<br/>DUT)]
    DUT -- virtual interface --> MON[Monitor]
    MON -- mailbox --> SCB[Scoreboard<br/>queue reference model]
    MON -- mailbox --> COV[Coverage<br/>op x state cross]
    subgraph ENV[environment]
        GEN
        DRV
        MON
        SCB
        COV
    end
    TOP[tb_top: clock, interface,<br/>DUT, assertions] --> ENV
```

| Component | Role | UVM equivalent |
|---|---|---|
| `fifo_txn` | `rand` fields + `constraint` blocks with `dist` weights per traffic mode | `uvm_sequence_item` |
| `generator` | Runs 7 traffic phases (write-heavy, read-heavy, balanced, idle gaps) | `uvm_sequence` |
| `driver` | Pulls transactions from a mailbox and drives pins on the falling edge | `uvm_driver` |
| `monitor` | Samples pins on every rising edge and broadcasts observed transactions | `uvm_monitor` + analysis port |
| `scoreboard` | SystemVerilog queue as golden model; checks data order, `full`, `empty`, `count` | `uvm_scoreboard` |
| `coverage` | Cross of operation × FIFO state, plus every occupancy level 0–16 | `covergroup` / `uvm_subscriber` |
| `environment` | Builds, connects and runs everything in parallel with `fork…join_none` | `uvm_env` |
| `tb_top` | Clock, interface, DUT and clocked protocol assertions | top module + `uvm_test` |

## Constrained-random stimulus

```systemverilog
constraint c_traffic {
    if (mode == WRITE_HEAVY) { wr_en dist {1 := 8, 0 := 2}; rd_en dist {1 := 2, 0 := 8}; }
    if (mode == READ_HEAVY)  { wr_en dist {1 := 2, 0 := 8}; rd_en dist {1 := 8, 0 := 2}; }
    if (mode == BALANCED)    { wr_en dist {1 := 5, 0 := 5}; rd_en dist {1 := 5, 0 := 5}; }
    if (mode == IDLE_GAPS)   { wr_en dist {1 := 1, 0 := 9}; rd_en dist {1 := 1, 0 := 9}; }
}
```

Biasing traffic by phase is what drives the FIFO into the hard-to-reach corners: full, empty, *write when full* and *read when empty*.

## Results (from CI)

```
=== FIFO constrained-random test: DEPTH=16, 7000 transactions ===

[COV] operation x state cross (hits)
[COV]           empty   partial    full
[COV]   idle      139      2164      87
[COV]   write      52      1557      76     <- write while full (must be ignored)
[COV]   read      115      1489      88     <- read while empty (must be ignored)
[COV]   both       34      1136      65
[COV] occupancy levels hit: 0 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16
[COV] functional coverage = 100.0%
[SCB] cycles checked = 7002, writes = 2779, reads = 2778, errors = 0

PASS: all checks passed, 100% functional coverage
```

The test only passes if the scoreboard reports **0 errors** and coverage reaches **100%**.

## Run it

```bash
sudo apt install verilator z3      # Verilator 5.x; z3 solves the constraints
make test                          # build + run (7000 transactions)
make test ARGS=+PER_PHASE=5000     # longer run
```

## Files

```
rtl/sync_fifo.v    DUT: parameterized FIFO with full / empty / count
tb/fifo_if.sv      interface
tb/fifo_pkg.sv     transaction, generator, driver, monitor, scoreboard, coverage, env
tb/tb_top.sv       top: clock, DUT, assertions, test
docs/INTERVIEW_NOTES.md
```

## Next steps

- Port the environment to **UVM 1.2** (agents, sequences, `uvm_config_db`, factory overrides)
- Replace hand-written bins with `covergroup`/`cross` on a commercial simulator
- Add SVA `property`/`assert property` checks
- Reuse the environment for the [async FIFO](https://github.com/Kiran1249/async-fifo-cdc) with two clock agents

## Author

**Kiran** · M.Tech VLSI · [GitHub](https://github.com/Kiran1249)
