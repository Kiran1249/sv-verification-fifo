# Interview notes: SystemVerilog verification

**1. Why a layered testbench instead of one big initial block?**
Separation of concerns. Stimulus (generator), pin wiggling (driver), observation (monitor) and checking (scoreboard) can each change on its own. The same monitor and scoreboard work for every test, and only the generator's constraints change. That's the idea UVM standardises.

**2. What does a mailbox do here?**
It's a thread-safe FIFO between concurrently running class tasks. The generator → driver mailbox is bounded (`new(1)`), so the generator can't run ahead of the driver: `put()` blocks until the driver has called `get()`.

**3. Why a virtual interface?**
Classes are dynamic objects and can't contain module ports or interface instances. A `virtual fifo_if` is a handle to the real interface in `tb_top`, which lets class code drive and sample DUT pins.

**4. Why drive on the falling edge and sample on the rising edge?**
To avoid race conditions. Inputs are stable for half a cycle before the DUT's active edge, and the monitor samples at that same edge, seeing exactly what the DUT saw. (UVM testbenches usually use clocking blocks with input/output skew for the same reason.)

**5. What is constrained-random verification? Why not directed tests?**
You describe the *legal space* of stimulus with constraints and let the solver pick values. It finds scenarios nobody thought to write, such as a simultaneous read and write while full. Directed tests are still used for specific corner cases and bring-up.

**6. `dist` with `:=` vs `:/`?**
`:=` gives the weight to *each value* in the range; `:/` divides the weight *across* the range. With single values (0/1) they behave the same.

**7. What's the difference between code coverage and functional coverage?**
Code coverage (line, branch, toggle, FSM) is automatic and shows what RTL was *exercised*. Functional coverage is written by the verification engineer from the spec and shows which *features and scenarios* were tested. You need both: 100% code coverage can still miss "write while full".

**8. Why is the cross of operation × state important?**
Bugs hide at the corners: write while full, read while empty, simultaneous read and write at the boundaries. The cross proves every combination happened at least once.

**9. How does the scoreboard predict the expected result?**
A SystemVerilog queue models the FIFO. On each observed cycle it checks the flags and `count` against the queue's size, compares `rdata` with `queue.pop_front()` on a valid read, and calls `push_back(wdata)` on a valid write. Reads are processed before writes to match first-word fall-through behaviour.

**10. How would you turn this into UVM?**
- `fifo_txn` extends `uvm_sequence_item`, and the generator becomes a `uvm_sequence`.
- The driver, monitor and sequencer go into a `uvm_agent`.
- The mailboxes to the scoreboard become `uvm_analysis_port` → `uvm_analysis_imp`.
- The virtual interface is passed through `uvm_config_db`.
- Tests extend `uvm_test` and select sequences using factory overrides.
