`timescale 1ns/1ps
// Interface bundling the FIFO pins, shared by the DUT and the testbench classes
interface fifo_if #(parameter DATA_W = 8, parameter DEPTH = 16) (input logic clk);
    logic                     rst_n;
    logic                     wr_en;
    logic                     rd_en;
    logic [DATA_W-1:0]        wdata;
    logic [DATA_W-1:0]        rdata;
    logic                     full;
    logic                     empty;
    logic [$clog2(DEPTH):0]   count;
endinterface
