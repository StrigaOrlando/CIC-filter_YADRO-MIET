`timescale 1ns / 1ps

// Проверка файлов MATLAB golden model через действительный valid/ready обмен
module tb_cic_golden_vectors #(
    parameter bit USE_MULTICHANNEL_TOP = 1'b1,
    parameter bit TAGGED_INPUT = 1'b1,
    parameter bit BACKPRESSURE = 1'b0,
    parameter string INPUT_FILE = "rtl_test_case_multichannel/input.txt",
    parameter string OUTPUT_FILE = "rtl_test_case_multichannel/rtl_output.txt",
    parameter int MAX_CYCLES = 1000000
);
    localparam int CHANNELS = USE_MULTICHANNEL_TOP ? cic_parameters_pkg::NUM_CHANNELS : 1;
    localparam int TID_W = (CHANNELS <= 1) ? 1 : $clog2(CHANNELS);
    localparam int DATA_IN_W = ((cic_parameters_pkg::IN_WIDTH + 7) / 8) * 8;
    localparam int DATA_OUT_BITS = cic_parameters_pkg::OUTPUT_MODE
        ? (cic_parameters_pkg::NORMALIZE ? cic_parameters_pkg::IN_WIDTH : cic_parameters_pkg::FULL_WIDTH)
            + (cic_parameters_pkg::COMP_AFR ? cic_parameters_pkg::COMP_GROWTH_W : 0)
        : cic_parameters_pkg::OUT_WIDTH;
    localparam int DATA_OUT_W = ((DATA_OUT_BITS + 7) / 8) * 8;
    localparam int DRAIN_CYCLES = CHANNELS * cic_parameters_pkg::CHANNEL_FIFO_DEPTH
        + 8 * cic_parameters_pkg::N + 64;

    logic clk = 0;
    logic rst_n = 0;
    logic [DATA_IN_W-1:0] din = '0;
    logic [TID_W-1:0] tid_in = '0, tid_out;
    logic valid_in = 0, ready_in;
    logic [DATA_OUT_W-1:0] dout;
    logic valid_out, ready_out = 0;
    int in_fd, out_fd;
    int unsigned accepted [0:CHANNELS-1];
    int unsigned received [0:CHANNELS-1];
    int unsigned cycle = 0;
    bit stalled = 0;
    logic [DATA_OUT_W-1:0] held_data;
    logic [TID_W-1:0] held_tid;

    always #2.5 clk = ~clk;

    generate
        if (USE_MULTICHANNEL_TOP) begin : gen_multichannel
            cic_multichannel_top dut (
                .i_clk(clk), .i_rst_n(rst_n),
                .i_din_tdata(din), .i_din_tid(tid_in),
                .i_din_vld(valid_in), .o_din_tready(ready_in),
                .o_dout_tdata(dout), .o_dout_tid(tid_out),
                .o_dout_vld(valid_out), .i_dout_tready(ready_out)
            );
        end else begin : gen_single
            cic_decimator_top #(.NUM_CHANNELS(1), .TID_WIDTH(1)) dut (
                .i_clk(clk), .i_rst_n(rst_n),
                .i_din_tdata(din), .i_din_tid(tid_in),
                .i_din_vld(valid_in), .o_din_tready(ready_in),
                .o_dout_tdata(dout), .o_dout_tid(tid_out),
                .o_dout_vld(valid_out), .i_dout_tready(ready_out)
            );
        end
    endgenerate

    // Backpressure детерминирован, входные данные удерживаются до handshake
    always @(negedge clk) begin
        if (!rst_n)
            ready_out <= 1'b0;
        else
            ready_out <= !BACKPRESSURE || (cycle % 32 < 16);
    end

    always @(posedge clk) begin
        if (!rst_n) begin
            cycle = 0;
            stalled = 0;
            foreach (accepted[c]) begin
                accepted[c] = 0;
                received[c] = 0;
            end
        end else begin
            cycle++;
            if (cycle > MAX_CYCLES)
                $fatal(1, "Timeout");
            if (valid_in && ready_in)
                accepted[tid_in]++;
            if (stalled && (!valid_out || dout !== held_data || tid_out !== held_tid))
                $fatal(1, "Output changed while stalled");
            stalled = valid_out && !ready_out;
            held_data = dout;
            held_tid = tid_out;
            if (valid_out && ready_out) begin
                if ($isunknown(tid_out) || int'(tid_out) >= CHANNELS)
                    $fatal(1, "Invalid output TID");
                received[tid_out]++;
                if (TAGGED_INPUT)
                    $fdisplay(out_fd, "%0d %0d", tid_out, $signed(dout[DATA_OUT_BITS-1:0]));
                else
                    $fdisplay(out_fd, "%0d", $signed(dout[DATA_OUT_BITS-1:0]));
            end
        end
    end

    initial begin : driver
        int scan_result, channel;
        longint signed sample;
        bit drain_done;
        if (!TAGGED_INPUT && CHANNELS != 1)
            $fatal(1, "Use tagged input for more than one channel");
        in_fd = $fopen(INPUT_FILE, "r");
        out_fd = $fopen(OUTPUT_FILE, "w");
        if (in_fd == 0 || out_fd == 0)
            $fatal(1, "Cannot open vector files");

        repeat (5) @(negedge clk);
        rst_n = 1;
        // Drive on falling edge, observe handshakes on rising edge
        forever begin
            if (TAGGED_INPUT)
                scan_result = $fscanf(in_fd, "%d %d", channel, sample);
            else begin
                channel = 0;
                scan_result = $fscanf(in_fd, "%d", sample);
            end
            if (scan_result == -1 || (scan_result == 0 && $feof(in_fd)))
                break;
            if (scan_result != (TAGGED_INPUT ? 2 : 1) || channel < 0 || channel >= CHANNELS)
                $fatal(1, "Invalid input sample");
            @(negedge clk);
            din = DATA_IN_W'(sample);
            tid_in = TID_W'(channel);
            valid_in = 1;
            do @(posedge clk); while (!ready_in);
            // valid/data remain stable until acceptance
        end
        @(negedge clk);
        valid_in = 0;
        $fclose(in_fd);

        drain_done = 0;
        while (!drain_done) begin
            @(negedge clk);
            drain_done = 1;
            foreach (received[c])
                if (received[c] < accepted[c] / cic_parameters_pkg::R)
                    drain_done = 0;
        end
        // Extra outputs are still recorded and counted
        repeat (DRAIN_CYCLES) @(negedge clk);
        $fclose(out_fd);
        foreach (received[c]) begin
            $display("TID %0d: %0d accepted, %0d received", c, accepted[c], received[c]);
            if (received[c] != accepted[c] / cic_parameters_pkg::R)
                $fatal(1, "Wrong output length for TID %0d", c);
        end
        $finish;
    end
endmodule
