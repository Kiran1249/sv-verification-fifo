`timescale 1ns/1ps
// Layered, class-based verification environment (UVM-style, without the library)
//
//   generator --mailbox--> driver --> DUT --> monitor --mailbox--> scoreboard
//                                                 \--------------> coverage
package fifo_pkg;

    localparam int DATA_W = 8;
    localparam int DEPTH  = 16;

    typedef enum int {WRITE_HEAVY, READ_HEAVY, BALANCED, IDLE_GAPS} traffic_e;

    // ------------------------------------------------------------------
    // Transaction: one clock cycle of stimulus (+ observed response)
    // ------------------------------------------------------------------
    class fifo_txn;
        rand bit              wr_en;
        rand bit              rd_en;
        rand bit [DATA_W-1:0] wdata;
        traffic_e             mode;

        // observed by the monitor
        bit [DATA_W-1:0]      rdata;
        bit                   full, empty;
        int                   count;

        constraint c_traffic {
            if (mode == WRITE_HEAVY) { wr_en dist {1 := 8, 0 := 2}; rd_en dist {1 := 2, 0 := 8}; }
            if (mode == READ_HEAVY)  { wr_en dist {1 := 2, 0 := 8}; rd_en dist {1 := 8, 0 := 2}; }
            if (mode == BALANCED)    { wr_en dist {1 := 5, 0 := 5}; rd_en dist {1 := 5, 0 := 5}; }
            if (mode == IDLE_GAPS)   { wr_en dist {1 := 1, 0 := 9}; rd_en dist {1 := 1, 0 := 9}; }
        }

        function string sprint();
            return $sformatf("wr=%0b rd=%0b wdata=%02h | rdata=%02h full=%0b empty=%0b count=%0d",
                             wr_en, rd_en, wdata, rdata, full, empty, count);
        endfunction
    endclass

    // ------------------------------------------------------------------
    // Generator: produces constrained-random transactions in phases
    // ------------------------------------------------------------------
    class generator;
        mailbox #(fifo_txn) gen2drv;
        int                 per_phase;
        event               done;

        function new(mailbox #(fifo_txn) gen2drv, int per_phase);
            this.gen2drv   = gen2drv;
            this.per_phase = per_phase;
        endfunction

        task run();
            traffic_e order[$] = '{WRITE_HEAVY, READ_HEAVY, BALANCED, WRITE_HEAVY,
                                   IDLE_GAPS, READ_HEAVY, BALANCED};
            foreach (order[p]) begin
                for (int i = 0; i < per_phase; i++) begin
                    fifo_txn t = new();
                    t.mode = order[p];
                    if (!t.randomize()) $fatal(1, "randomize failed");
                    gen2drv.put(t);
                end
            end
            -> done;
        endtask
    endclass

    // ------------------------------------------------------------------
    // Driver: converts transactions to pin activity (drives on negedge)
    // ------------------------------------------------------------------
    class driver;
        virtual fifo_if     vif;
        mailbox #(fifo_txn) gen2drv;
        int                 driven;

        function new(virtual fifo_if vif, mailbox #(fifo_txn) gen2drv);
            this.vif     = vif;
            this.gen2drv = gen2drv;
        endfunction

        task reset();
            vif.rst_n = 0;
            vif.wr_en = 0;
            vif.rd_en = 0;
            vif.wdata = 0;
            repeat (3) @(posedge vif.clk);
            @(negedge vif.clk);
            vif.rst_n = 1;
        endtask

        task run();
            fifo_txn t;
            forever begin
                gen2drv.get(t);
                @(negedge vif.clk);
                vif.wr_en = t.wr_en;
                vif.rd_en = t.rd_en;
                vif.wdata = t.wdata;
                driven++;
            end
        endtask
    endclass

    // ------------------------------------------------------------------
    // Monitor: samples every active clock edge, sends to scoreboard + coverage
    // ------------------------------------------------------------------
    class monitor;
        virtual fifo_if     vif;
        mailbox #(fifo_txn) mon2scb;
        mailbox #(fifo_txn) mon2cov;

        function new(virtual fifo_if vif, mailbox #(fifo_txn) mon2scb, mailbox #(fifo_txn) mon2cov);
            this.vif     = vif;
            this.mon2scb = mon2scb;
            this.mon2cov = mon2cov;
        endfunction

        task run();
            forever begin
                fifo_txn t;
                @(posedge vif.clk);
                if (!vif.rst_n) continue;
                t       = new();
                t.wr_en = vif.wr_en;
                t.rd_en = vif.rd_en;
                t.wdata = vif.wdata;
                t.rdata = vif.rdata;
                t.full  = vif.full;
                t.empty = vif.empty;
                t.count = int'(vif.count);
                mon2scb.put(t);
                mon2cov.put(t);
            end
        endtask
    endclass

    // ------------------------------------------------------------------
    // Scoreboard: reference model (queue) + checkers
    // ------------------------------------------------------------------
    class scoreboard;
        mailbox #(fifo_txn) mon2scb;
        bit [DATA_W-1:0]    model[$];
        int                 checked, errors, writes, reads;

        function new(mailbox #(fifo_txn) mon2scb);
            this.mon2scb = mon2scb;
        endfunction

        function void error(string msg, fifo_txn t);
            errors++;
            if (errors <= 10) $display("[SCB] ERROR: %s  (%s)", msg, t.sprint());
        endfunction

        task run();
            fifo_txn t;
            forever begin
                bit was_full, was_empty;
                mon2scb.get(t);
                checked++;
                was_full  = (model.size() == DEPTH);
                was_empty = (model.size() == 0);

                // flag / count checks against the model (pre-edge state)
                if (t.full  != was_full)        error("full flag mismatch", t);
                if (t.empty != was_empty)       error("empty flag mismatch", t);
                if (t.count != model.size())    error($sformatf("count != %0d", model.size()), t);

                // read: first-word fall-through data must match the oldest entry
                if (t.rd_en && !was_empty) begin
                    bit [DATA_W-1:0] exp = model.pop_front();
                    if (t.rdata != exp) error($sformatf("rdata != %02h", exp), t);
                    reads++;
                end
                // write: ignored when full
                if (t.wr_en && !was_full) begin
                    model.push_back(t.wdata);
                    writes++;
                end
            end
        endtask
    endclass

    // ------------------------------------------------------------------
    // Functional coverage (hand-written bins; mirrors a covergroup with
    // a cross of operation x FIFO state, plus corner-case bins)
    // ------------------------------------------------------------------
    class coverage;
        mailbox #(fifo_txn) mon2cov;
        int op_x_state[4][3];     // op {idle, write, read, both} x state {empty, partial, full}
        int level_hit[DEPTH+1];   // every occupancy level 0..DEPTH

        function new(mailbox #(fifo_txn) mon2cov);
            this.mon2cov = mon2cov;
        endfunction

        task run();
            fifo_txn t;
            forever begin
                int op, st;
                mon2cov.get(t);
                op = {t.rd_en, t.wr_en};
                st = t.empty ? 0 : (t.full ? 2 : 1);
                op_x_state[op][st]++;
                if (t.count >= 0 && t.count <= DEPTH) level_hit[t.count]++;
            end
        endtask

        function real percent();
            int hit = 0, total = 0;
            foreach (op_x_state[o, s]) begin total++; if (op_x_state[o][s] > 0) hit++; end
            foreach (level_hit[l])     begin total++; if (level_hit[l] > 0)     hit++; end
            return 100.0 * hit / total;
        endfunction

        function void report();
            string ops[4] = '{"idle ", "write", "read ", "both "};
            $display("\n[COV] operation x state cross (hits)");
            $display("[COV]           empty   partial    full");
            foreach (ops[o])
                $display("[COV]   %s %7d %9d %7d", ops[o],
                         op_x_state[o][0], op_x_state[o][1], op_x_state[o][2]);
            $write("[COV] occupancy levels hit:");
            foreach (level_hit[l]) if (level_hit[l] > 0) $write(" %0d", l);
            $display("\n[COV] functional coverage = %0.1f%%", percent());
        endfunction
    endclass

    // ------------------------------------------------------------------
    // Environment: builds and connects all components
    // ------------------------------------------------------------------
    class environment;
        generator  gen;
        driver     drv;
        monitor    mon;
        scoreboard scb;
        coverage   cov;
        mailbox #(fifo_txn) gen2drv, mon2scb, mon2cov;
        virtual fifo_if vif;

        function new(virtual fifo_if vif, int per_phase);
            this.vif = vif;
            gen2drv = new(1);          // bounded: generator stays in step with driver
            mon2scb = new();
            mon2cov = new();
            gen = new(gen2drv, per_phase);
            drv = new(vif, gen2drv);
            mon = new(vif, mon2scb, mon2cov);
            scb = new(mon2scb);
            cov = new(mon2cov);
        endfunction

        task run();
            drv.reset();
            fork
                gen.run();
                drv.run();
                mon.run();
                scb.run();
                cov.run();
            join_none
            @(gen.done);
            repeat (5) @(posedge vif.clk);   // let the last transactions drain
        endtask

        function bit report();
            real c = cov.percent();
            cov.report();
            $display("[SCB] cycles checked = %0d, writes = %0d, reads = %0d, errors = %0d",
                     scb.checked, scb.writes, scb.reads, scb.errors);
            return (scb.errors == 0) && (c == 100.0);
        endfunction
    endclass

endpackage
