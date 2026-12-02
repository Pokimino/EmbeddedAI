`timescale 1ns/1ps

module dense_f32_tb;
    logic clk_s = 0;
    always #5 clk_s = ~clk_s;

    logic rst_s = 1, start_s = 0;
    logic x_addr_s, y_idx_s;
    logic [1:0] w_addr_s;
    logic [31:0] x_s, w_s, bias_s, y_s;
    logic y_valid_s, done_s;

    logic [31:0] x_mem_s [0:1];
    logic [31:0] w_mem_s [0:3];
    logic [31:0] bias_mem_s [0:1];

    always @(posedge clk_s) begin
    x_s    <= x_mem_s[x_addr_s];
    w_s    <= w_mem_s[w_addr_s];
    bias_s <= bias_mem_s[y_idx_s];
    end

    dense_f32 dut (
        .clk_i(clk_s), .rst_i(rst_s), .start_i(start_s),
        .x_addr_o(x_addr_s), .w_addr_o(w_addr_s), .y_idx_o(y_idx_s),
        .x_i(x_s), .w_i(w_s), .bias_i(bias_s),
        .y_o(y_s), .y_valid_o(y_valid_s), .done_o(done_s)
    );

    initial begin
        x_mem_s[0] = 32'h40000000; //  2.0
        x_mem_s[1] = 32'hc0800000; // -4.0

        w_mem_s[0] = 32'h40400000; // W[0][0] =  3.0
        w_mem_s[1] = 32'h3f800000; // W[0][1] =  1.0
        w_mem_s[2] = 32'h40000000; // W[1][0] =  2.0
        w_mem_s[3] = 32'hbf800000; // W[1][1] = -1.0

        bias_mem_s[0] = 32'h40a00000; //  5.0
        bias_mem_s[1] = 32'hbf000000; // -0.5

        repeat (4) @(negedge clk_s);
        rst_s   = 0;
        start_s = 1;
        @(negedge clk_s);
        start_s = 0;

        while (y_valid_s !== 1'b1)
            @(negedge clk_s);

        if ({y_idx_s, y_s, done_s} !== {1'b0, 32'h40400000, 1'b0})
            $fatal(1, "Sortie 0 : index=%b, valeur=%h, done=%b",
                   y_idx_s, y_s, done_s);
        $display("OK y[0] = 3.0");

        @(negedge clk_s);
        while (y_valid_s !== 1'b1)
            @(negedge clk_s);

        if ({y_idx_s, y_s, done_s} !== {1'b1, 32'h40b00000, 1'b1})
            $fatal(1, "Sortie 1 : index=%b, valeur=%h, done=%b",
                   y_idx_s, y_s, done_s);
        $display("OK y[1] = 5.5");
        $display("PASS dense_f32 2x2");
        $finish;
    end

    initial begin
        #20000;
        $fatal(1, "Timeout dense_f32");
    end
endmodule