`timescale 1ns/1ps

module neuron_f32_tb;
    logic clk_s = 0;
    always #5 clk_s = ~clk_s;

    logic rst_s = 1, start_s = 0;
    logic in_valid_s = 0, in_last_s = 0;
    logic [31:0] bias_s = 0, x_s = 0, w_s = 0;
    logic in_ready_s, done_s;
    logic [31:0] result_s;

    neuron_f32 dut (
        .clk_i(clk_s),
        .rst_i(rst_s),
        .start_i(start_s),
        .bias_i(bias_s),
        .in_valid_i(in_valid_s),
        .in_ready_o(in_ready_s),
        .in_last_i(in_last_s),
        .x_i(x_s),
        .w_i(w_s),
        .done_o(done_s),
        .result_o(result_s)
    );

    initial begin
        repeat (4) @(negedge clk_s);
        rst_s = 0;

        // Test 1 : 2*3 + (-4)*2 + 5 = 3
        bias_s  = 32'h40a00000; // 5.0
        start_s = 1;

        @(negedge clk_s);
        start_s    = 0;
        x_s        = 32'h40000000; // 2.0
        w_s        = 32'h40400000; // 3.0
        in_last_s  = 0;
        in_valid_s = 1;

        @(posedge clk_s);
        while (in_ready_s !== 1'b1)
            @(posedge clk_s);

        // La première paire a été acceptée. On présente la seconde.
        @(negedge clk_s);
        x_s       = 32'hc0800000; // -4.0
        w_s       = 32'h40000000; //  2.0
        in_last_s = 1;

        @(posedge clk_s);
        while (in_ready_s !== 1'b1)
            @(posedge clk_s);

        @(negedge clk_s);
        in_valid_s = 0;

        while (done_s !== 1'b1)
            @(negedge clk_s);

        if (result_s !== 32'h40400000)
            $fatal(1, "Test 1 : obtenu %h, attendu 40400000", result_s);
        $display("OK test 1 : %h", result_s);

        // Test 2, sans reset : 0.5*0.75 - 0.125 = 0.25
        @(negedge clk_s);
        bias_s  = 32'hbe000000; // -0.125
        start_s = 1;

        @(negedge clk_s);
        start_s    = 0;
        x_s        = 32'h3f000000; // 0.5
        w_s        = 32'h3f400000; // 0.75
        in_last_s  = 1;
        in_valid_s = 1;

        @(posedge clk_s);
        while (in_ready_s !== 1'b1)
            @(posedge clk_s);

        @(negedge clk_s);
        in_valid_s = 0;

        while (done_s !== 1'b1)
            @(negedge clk_s);

        if (result_s !== 32'h3e800000)
            $fatal(1, "Test 2 : obtenu %h, attendu 3e800000", result_s);
        $display("OK test 2 : %h", result_s);

        $display("PASS neuron_f32");
        $finish;
    end

    initial begin
        #20000;
        $fatal(1, "Timeout : le neurone ne termine pas");
    end
endmodule