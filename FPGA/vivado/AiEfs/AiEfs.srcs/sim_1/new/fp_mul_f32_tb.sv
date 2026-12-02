`timescale 1ns/1ps

module fp_mul_f32_tb;
    logic clk = 0;
    always #5 clk = ~clk;

    logic valid_in = 0;
    logic [31:0] a = 0, b = 0;
    wire valid_out;
    wire [31:0] product;

    fp_mul_f32 dut (
        .aclk(clk),
        .s_axis_a_tvalid(valid_in),
        .s_axis_a_tdata(a),
        .s_axis_b_tvalid(valid_in),
        .s_axis_b_tdata(b),
        .m_axis_result_tvalid(valid_out),
        .m_axis_result_tdata(product)
    );

    task automatic check_mul(
        input logic [31:0] x,
        input logic [31:0] w,
        input logic [31:0] expected
    );
        int cycles;

        @(negedge clk);
        a = x;
        b = w;
        valid_in = 1;

        @(negedge clk);
        valid_in = 0;

        cycles = 0;
        while (valid_out !== 1'b1 && cycles < 256) begin
            @(negedge clk);
            cycles++;
        end

        if (valid_out !== 1'b1)
            $fatal(1, "Timeout pour %h * %h", x, w);

        if (product !== expected)
            $fatal(1, "%h * %h : obtenu %h, attendu %h",
                   x, w, product, expected);

        $display("OK : %h * %h = %h", x, w, product);
    endtask

    initial begin
        repeat (4) @(negedge clk);
        check_mul(32'h40000000, 32'h40400000, 32'h40c00000); // 2 * 3 = 6
        check_mul(32'hc0800000, 32'h40000000, 32'hc1000000); // -4 * 2 = -8
        check_mul(32'h3f000000, 32'h3f400000, 32'h3ec00000); // 0.5 * 0.75 = 0.375
        $display("PASS fp_mul_f32");
        $finish;
    end
endmodule