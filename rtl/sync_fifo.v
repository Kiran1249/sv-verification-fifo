`timescale 1ns/1ps
// Synchronous (single-clock) FIFO, first-word fall-through.
// Uses (ADDR_W+1)-bit pointers: equal pointers = empty, equal addresses with
// different MSBs = full. Writes when full and reads when empty are ignored.
module sync_fifo #(
    parameter DATA_W = 8,
    parameter DEPTH  = 16                       // must be a power of 2
) (
    input  wire              clk,
    input  wire              rst_n,
    input  wire              wr_en,
    input  wire [DATA_W-1:0] wdata,
    input  wire              rd_en,
    output wire [DATA_W-1:0] rdata,
    output wire              full,
    output wire              empty,
    output wire [$clog2(DEPTH):0] count
);
    localparam ADDR_W = $clog2(DEPTH);

    reg [DATA_W-1:0] mem [0:DEPTH-1];
    reg [ADDR_W:0]   wptr, rptr;

    wire do_write = wr_en & ~full;
    wire do_read  = rd_en & ~empty;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            wptr <= {(ADDR_W+1){1'b0}};
            rptr <= {(ADDR_W+1){1'b0}};
        end else begin
            if (do_write) wptr <= wptr + 1'b1;
            if (do_read)  rptr <= rptr + 1'b1;
        end
    end

    always @(posedge clk) begin
        if (do_write)
            mem[wptr[ADDR_W-1:0]] <= wdata;
    end

    assign rdata = mem[rptr[ADDR_W-1:0]];
    assign empty = (wptr == rptr);
    assign full  = (wptr[ADDR_W] != rptr[ADDR_W]) &&
                   (wptr[ADDR_W-1:0] == rptr[ADDR_W-1:0]);
    assign count = wptr - rptr;
endmodule
