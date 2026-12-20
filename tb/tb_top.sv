// Top-level testbench: clock, interface, DUT and the test itself
`timescale 1ns/1ps

module tb_top;
    import fifo_pkg::*;

    logic clk = 0;
    always #5 clk = ~clk;

    fifo_if #(.DATA_W(DATA_W), .DEPTH(DEPTH)) vif (clk);

    sync_fifo #(.DATA_W(DATA_W), .DEPTH(DEPTH)) dut (
        .clk(clk), .rst_n(vif.rst_n),
        .wr_en(vif.wr_en), .wdata(vif.wdata),
        .rd_en(vif.rd_en), .rdata(vif.rdata),
        .full(vif.full), .empty(vif.empty), .count(vif.count)
    );

    // ------------------------------------------------------------------
    // Concurrent-style protocol checks, written as clocked procedural
    // assertions so they run on open-source simulators too
    // ------------------------------------------------------------------
    int assert_fail = 0;
    always @(posedge clk) if (vif.rst_n) begin
        if (vif.full && vif.empty) begin
            assert_fail++; $display("[ASSERT] full and empty both high at %0t", $time);
        end
        if (vif.count > DEPTH) begin
            assert_fail++; $display("[ASSERT] count %0d > DEPTH at %0t", vif.count, $time);
        end
        if (vif.full != (vif.count == DEPTH)) begin
            assert_fail++; $display("[ASSERT] full disagrees with count at %0t", $time);
        end
    end

    initial begin
        environment env;
        int per_phase = 1000;
        void'($value$plusargs("PER_PHASE=%d", per_phase));

        $display("=== FIFO constrained-random test: DEPTH=%0d, %0d transactions ===",
                 DEPTH, 7 * per_phase);
        env = new(vif, per_phase);
        env.run();

        if (env.report() && assert_fail == 0)
            $display("\nPASS: all checks passed, 100%% functional coverage");
        else
            $display("\nFAIL: assertion failures = %0d (see log)", assert_fail);
        $finish;
    end
endmodule
