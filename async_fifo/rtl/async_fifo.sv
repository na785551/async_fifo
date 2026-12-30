`timescale 1ns/1ps

module async_fifo #(
    parameter integer DATA_WIDTH = 8,
    parameter integer ADDR_WIDTH = 3
) (
    input  logic                  wclk,
    input  logic                  rclk,
    input  logic                  wrst_n,
    input  logic                  rrst_n,

    input  logic                  winc,
    input  logic [DATA_WIDTH-1:0] wdata,
    output logic                  wfull,

    input  logic                  rinc,
    output logic [DATA_WIDTH-1:0] rdata,
    output logic                  rempty
);

    localparam integer DEPTH = (1 << ADDR_WIDTH);

    // Dual-clock storage: write in wclk domain, read combinationally.
    logic [DATA_WIDTH-1:0] mem [0:DEPTH-1];

    // Each pointer has one extra MSB to distinguish full from empty.
    logic [ADDR_WIDTH:0] wbin,  wgray;
    logic [ADDR_WIDTH:0] rbin,  rgray;
    logic [ADDR_WIDTH:0] wbin_next, wgray_next;
    logic [ADDR_WIDTH:0] rbin_next, rgray_next;

    // Gray pointers synchronized into the opposite clock domain.
    (* ASYNC_REG = "TRUE" *) logic [ADDR_WIDTH:0] rgray_wsync1, rgray_wsync2;
    (* ASYNC_REG = "TRUE" *) logic [ADDR_WIDTH:0] wgray_rsync1, wgray_rsync2;

    logic wfull_next;
    logic rempty_next;

    // Pointer movement is permitted only when the corresponding
    // enable is asserted and the FIFO is not full/empty.
    always_comb begin
        wbin_next  = wbin + ((winc && !wfull) ? 1'b1 : 1'b0);
        wgray_next = (wbin_next >> 1) ^ wbin_next;

        rbin_next  = rbin + ((rinc && !rempty) ? 1'b1 : 1'b0);
        rgray_next = (rbin_next >> 1) ^ rbin_next;
    end

    // Write-domain binary and Gray pointers.
    always_ff @(posedge wclk or negedge wrst_n) begin
        if (!wrst_n) begin
            wbin  <= '0;
            wgray <= '0;
        end else begin
            wbin  <= wbin_next;
            wgray <= wgray_next;
        end
    end

    // Read-domain binary and Gray pointers.
    always_ff @(posedge rclk or negedge rrst_n) begin
        if (!rrst_n) begin
            rbin  <= '0;
            rgray <= '0;
        end else begin
            rbin  <= rbin_next;
            rgray <= rgray_next;
        end
    end

    // Synchronize read Gray pointer into write clock domain.
    always_ff @(posedge wclk or negedge wrst_n) begin
        if (!wrst_n) begin
            rgray_wsync1 <= '0;
            rgray_wsync2 <= '0;
        end else begin
            rgray_wsync1 <= rgray;
            rgray_wsync2 <= rgray_wsync1;
        end
    end

    // Synchronize write Gray pointer into read clock domain.
    always_ff @(posedge rclk or negedge rrst_n) begin
        if (!rrst_n) begin
            wgray_rsync1 <= '0;
            wgray_rsync2 <= '0;
        end else begin
            wgray_rsync1 <= wgray;
            wgray_rsync2 <= wgray_rsync1;
        end
    end

    // Full when the NEXT write Gray pointer equals the synchronized
    // read Gray pointer with its two most-significant bits inverted.
    // ADDR_WIDTH must be at least 2.
    always_comb begin
        wfull_next =
            (wgray_next ==
             {~rgray_wsync2[ADDR_WIDTH:ADDR_WIDTH-1],
                rgray_wsync2[ADDR_WIDTH-2:0]});
    end

    // Empty when the NEXT read Gray pointer equals synchronized
    // write Gray pointer.
    always_comb begin
        rempty_next = (rgray_next == wgray_rsync2);
    end

    // Register flags in their respective clock domains.
    always_ff @(posedge wclk or negedge wrst_n) begin
        if (!wrst_n)
            wfull <= 1'b0;
        else
            wfull <= wfull_next;
    end

    always_ff @(posedge rclk or negedge rrst_n) begin
        if (!rrst_n)
            rempty <= 1'b1;
        else
            rempty <= rempty_next;
    end

    // Memory write is blocked while full.
    always_ff @(posedge wclk) begin
        if (wrst_n && winc && !wfull)
            mem[wbin[ADDR_WIDTH-1:0]] <= wdata;
    end

    // Combinational read. Return zero while empty so rdata is not X
    // merely because the FIFO contains no valid word.
    always_comb begin
        if (rempty)
            rdata = '0;
        else
            rdata = mem[rbin[ADDR_WIDTH-1:0]];
    end

endmodule
