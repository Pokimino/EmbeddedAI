`timescale 1ns/1ps

module dense_mnist_f32_tb;
    logic clk_s = 0;
    always #5 clk_s = ~clk_s;

    logic rst_s = 1, start_s = 0;
    logic [9:0] x_addr_s;
    logic [18:0] w_addr_s;
    logic [8:0] y_idx_s;
    logic [31:0] x_s, w_s, bias_s, y_s;
    logic y_valid_s, done_s;
    integer count_s = 0;

    dense_mnist_f32 dut (
        .clk_i(clk_s), .rst_i(rst_s), .start_i(start_s),
        .x_addr_o(x_addr_s), .w_addr_o(w_addr_s), .y_idx_o(y_idx_s),
        .x_i(x_s), .w_i(w_s), .bias_i(bias_s),
        .y_o(y_s), .y_valid_o(y_valid_s), .done_o(done_s)
    );

    always @(posedge clk_s) begin
        case (x_addr_s)
            10'd0:   x_s <= 32'h40000000; //  2.0
            10'd783: x_s <= 32'hc0800000; // -4.0
            default: x_s <= 32'h00000000;
        endcase

        case (w_addr_s)
            19'd0:      w_s <= 32'h40400000; // W[0][0]     =  3.0
            19'd511:    w_s <= 32'h3f800000; // W[0][511]   =  1.0
            19'd400896: w_s <= 32'h40000000; // W[783][0]   =  2.0
            19'd401407: w_s <= 32'hbf800000; // W[783][511] = -1.0
            default:    w_s <= 32'h00000000;
        endcase

        case (y_idx_s)
            9'd0:   bias_s <= 32'h40a00000; //  5.0
            9'd511: bias_s <= 32'hbf000000; // -0.5
            default: bias_s <= 32'h00000000;
        endcase
    end

    initial begin
        repeat (4) @(negedge clk_s);
        rst_s = 0;
        start_s = 1;
        @(negedge clk_s);
        start_s = 0;
    end

    always @(negedge clk_s) begin
        if (y_valid_s) begin
            if (y_idx_s !== count_s[8:0])
                $fatal(1, "Ordre incorrect : y[%0d], attendu %0d",
                       y_idx_s, count_s);

            case (y_idx_s)
                9'd0:   if (y_s !== 32'h40400000) $fatal(1, "y[0]=%h", y_s);
                9'd511: if (y_s !== 32'h40b00000) $fatal(1, "y[511]=%h", y_s);
                default: if (y_s !== 32'h00000000)
                    $fatal(1, "y[%0d]=%h", y_idx_s, y_s);
            endcase

            if (done_s !== (count_s == 511))
                $fatal(1, "DONE incorrect apres y[%0d]", y_idx_s);

            count_s = count_s + 1;
            if (count_s == 1 || count_s % 64 == 0)
                $display("Sorties verifiees : %0d/512", count_s);
            if (done_s) begin
                $display("PASS dense_mnist_f32 : %0d sorties", count_s);
                $finish;
            end
        end
    end

    initial begin
        #200_000_000;
        $fatal(1, "Timeout : %0d sorties", count_s);
    end
endmodule