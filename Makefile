# Requires Verilator 5.x (with --timing support)
TOP   := tb_top
SRCS  := rtl/sync_fifo.v tb/fifo_if.sv tb/fifo_pkg.sv tb/tb_top.sv
VFLAGS := --binary --timing -j 0 --top-module $(TOP) -Wno-fatal -Wno-lint -Wno-style

.PHONY: test clean
test: obj_dir/V$(TOP)
	@./obj_dir/V$(TOP) $(ARGS) | tee sim.log; grep -q "^PASS" sim.log || { echo "TEST FAILED"; exit 1; }

obj_dir/V$(TOP): $(SRCS)
	verilator $(VFLAGS) $(SRCS)

clean:
	rm -rf obj_dir sim.log
