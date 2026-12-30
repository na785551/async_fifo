`timescale 1ns/1ps

module tb_async_fifo #(
    parameter real WCLK_HALF = 5.0,   // 10 ns write-clock period
    parameter real RCLK_HALF = 8.5    // 17 ns read-clock period
);

    localparam integer DATA_WIDTH = 8;
    localparam integer ADDR_WIDTH = 3;
    localparam integer DEPTH = (1 << ADDR_WIDTH);

    logic wclk = 1'b0;
    logic rclk = 1'b0;
    logic wrst_n = 1'b0;
    logic rrst_n = 1'b0;

    logic winc = 1'b0;
    logic [DATA_WIDTH-1:0] wdata = '0;
    logic wfull;

    logic rinc = 1'b0;
    logic [DATA_WIDTH-1:0] rdata;
    logic rempty;

    logic [DATA_WIDTH-1:0] expected [0:4095];
    integer write_index = 0;
    integer read_index  = 0;
    integer checks = 0;
    integer errors = 0;
    integer i;

    async_fifo #(
        .DATA_WIDTH(DATA_WIDTH),
        .ADDR_WIDTH(ADDR_WIDTH)
    ) dut (
        .wclk(wclk),
        .rclk(rclk),
        .wrst_n(wrst_n),
        .rrst_n(rrst_n),
        .winc(winc),
        .wdata(wdata),
        .wfull(wfull),
        .rinc(rinc),
        .rdata(rdata),
        .rempty(rempty)
    );

    // Independent clocks. Change these parameters to test other ratios.
    always #(WCLK_HALF) wclk = ~wclk;
    always #(RCLK_HALF) rclk = ~rclk;

    task automatic report_check(input logic condition, input string message);
        begin
            checks = checks + 1;
            if (condition === 1'b1)
                $display("PASS: %s", message);
            else begin
                errors = errors + 1;
                $display("FAIL: %s", message);
            end
        end
    endtask

    task automatic reset_fifo;
        begin
            wrst_n = 1'b0;
            rrst_n = 1'b0;
            winc = 1'b0;
            rinc = 1'b0;
            wdata = '0;
            repeat (3) @(negedge wclk);
            wrst_n = 1'b1;
            rrst_n = 1'b1;
            write_index = 0;
            read_index = 0;
            repeat (3) @(negedge wclk);
            repeat (3) @(negedge rclk);
        end
    endtask

    task automatic fifo_write(input logic [DATA_WIDTH-1:0] data_value);
        begin
            @(negedge wclk);
            while (wfull)
                @(negedge wclk);
            wdata = data_value;
            winc = 1'b1;
            @(posedge wclk);
            expected[write_index] = data_value;
            write_index = write_index + 1;
            @(negedge wclk);
            winc = 1'b0;
        end
    endtask

    task automatic fifo_read;
        logic [DATA_WIDTH-1:0] received;
        begin
            @(negedge rclk);
            while (rempty)
                @(negedge rclk);
            rinc = 1'b1;
            @(posedge rclk);
            received = rdata; // sampled before the pointer's NBA update
            if (read_index < write_index) begin
                report_check(received === expected[read_index],
                             $sformatf("read[%0d] expected=%02h received=%02h",
                                       read_index, expected[read_index], received));
            end else begin
                report_check(1'b0, "scoreboard underflow");
            end
            read_index = read_index + 1;
            @(negedge rclk);
            rinc = 1'b0;
        end
    endtask

    task automatic attempt_write_while_full;
        integer old_index;
        begin
            old_index = write_index;
            @(negedge wclk);
            wdata = 8'hEE;
            winc = 1'b1;
            @(posedge wclk);
            @(negedge wclk);
            winc = 1'b0;
            report_check(wfull && (write_index == old_index),
                         "write while full is blocked");
        end
    endtask

    task automatic attempt_read_while_empty;
        integer old_index;
        begin
            old_index = read_index;
            @(negedge rclk);
            rinc = 1'b1;
            @(posedge rclk);
            @(negedge rclk);
            rinc = 1'b0;
            report_check(rempty && (read_index == old_index),
                         "read while empty is blocked");
        end
    endtask

    initial begin
        // Global timeout prevents a stuck testbench from hanging forever.
        fork
            begin
                #2000000;
                $display("FAIL: global simulation timeout");
                $finish;
            end
        join_none

        $display("==================================================");
        $display(" ASYNCHRONOUS FIFO SELF-CHECKING TESTBENCH");
        $display(" DATA_WIDTH=%0d DEPTH=%0d WCLK=%0.1f ns RCLK=%0.1f ns",
                 DATA_WIDTH, DEPTH, 2.0*WCLK_HALF, 2.0*RCLK_HALF);
        $display("==================================================");

        // TEST 1: reset values and known flags.
        reset_fifo();
        report_check((wfull === 1'b0) && (rempty === 1'b1),
                     "reset: wfull=0 and rempty=1");
        report_check((^wfull !== 1'bx) && (^rempty !== 1'bx),
                     "reset: flags contain no X/Z");

        // TEST 2: one write followed by one read.
        fifo_write(8'hA5);
        repeat (4) @(negedge rclk);
        report_check(rempty === 1'b0, "single write makes FIFO non-empty");
        fifo_read();
        repeat (4) @(negedge rclk);
        report_check(rempty === 1'b1, "single read makes FIFO empty");

        // TEST 3: fill to exactly DEPTH; full must not assert early.
        reset_fifo();
        for (i = 0; i < DEPTH; i = i + 1) begin
            fifo_write(8'h20 + i);
            repeat (2) @(negedge wclk);
            if (i < DEPTH-1)
                report_check(wfull === 1'b0, "full must not assert before DEPTH writes");
        end
        repeat (2) @(negedge wclk);
        report_check(wfull === 1'b1, "FIFO asserts full after DEPTH writes");
        attempt_write_while_full();

        // TESTS 4 and 5: drain and preserve data order.
        for (i = 0; i < DEPTH; i = i + 1)
            fifo_read();
        repeat (4) @(negedge rclk);
        report_check(rempty === 1'b1, "draining all entries asserts empty");
        attempt_read_while_empty();

        // TEST 5 continued: a known ordered sequence.
        reset_fifo();
        for (i = 0; i < 5; i = i + 1)
            fifo_write(8'h40 + i);
        for (i = 0; i < 5; i = i + 1)
            fifo_read();

        // TEST 9: wrap-around several times.
        reset_fifo();
        for (i = 0; i < 40; i = i + 1)
            fifo_write(i);
        for (i = 0; i < 40; i = i + 1)
            fifo_read();
        report_check(write_index == read_index, "wrap-around: all words consumed");

        // TEST 10: simultaneous activity around a partially filled FIFO.
        reset_fifo();
        for (i = 0; i < 4; i = i + 1)
            fifo_write(8'h60 + i);
        fork
            begin : simultaneous_writer
                integer wi;
                for (wi = 0; wi < 32; wi = wi + 1) begin
                    fifo_write(8'h80 + wi);
                    if (($urandom % 3) == 0) @(negedge wclk);
                end
            end
            begin : simultaneous_reader
                integer ri;
                for (ri = 0; ri < 36; ri = ri + 1) begin
                    fifo_read();
                    if (($urandom % 3) == 0) @(negedge rclk);
                end
            end
        join
        report_check(write_index == read_index,
                     "simultaneous read/write: scoreboard fully drained");

        // TEST 11: reset while data is inside the FIFO.
        reset_fifo();
        for (i = 0; i < 4; i = i + 1)
            fifo_write(8'hB0 + i);
        reset_fifo();
        report_check((wfull === 1'b0) && (rempty === 1'b1),
                     "mid-operation reset clears FIFO flags");
        attempt_read_while_empty();

        // TEST 12: randomized concurrent transfers with independent idle gaps.
        reset_fifo();
        fork
            begin : random_writer
                integer wi;
                for (wi = 0; wi < 200; wi = wi + 1) begin
                    fifo_write($urandom);
                    repeat ($urandom_range(0,2)) @(negedge wclk);
                end
            end
            begin : random_reader
                integer ri;
                for (ri = 0; ri < 200; ri = ri + 1) begin
                    fifo_read();
                    repeat ($urandom_range(0,2)) @(negedge rclk);
                end
            end
        join
        report_check(write_index == read_index,
                     "random test: all written words were read");

        $display("==================================================");
        $display("SIMULATION SUMMARY: checks=%0d errors=%0d", checks, errors);
        if (errors == 0)
            $display("OVERALL RESULT: PASS");
        else
            $display("OVERALL RESULT: FAIL");
        $display("==================================================");
        $finish;
    end

endmodule
