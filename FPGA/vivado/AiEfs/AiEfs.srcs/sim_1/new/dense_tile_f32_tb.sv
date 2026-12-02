`timescale 1ns/1ps
module dense_tile_f32_tb;
    logic clk_s = 0;
    always #5 clk_s = ~clk_s;

    logic rst_s = 1, start_s = 0;
    logic [9:0] n_in_s = 0;
    logic [3:0] n_out_s = 0;
    logic busy_s, done_s, error_s;
    logic bram_en_s;
    logic [3:0] bram_we_s;
    logic [12:0] bram_addr_s;
    logic [31:0] bram_wdata_s, bram_rdata_s;
    logic [31:0] mem_s [0:8191];

    integer sizes_s [0:4];
    logic [31:0] expected_s [0:7];
    integer n_s, valid_s;

    dense_tile_f32 dut (
        .clk_i(clk_s), .rst_i(rst_s), .start_i(start_s),
        .n_in_i(n_in_s), .n_out_i(n_out_s),
        .busy_o(busy_s), .done_o(done_s), .error_o(error_s),
        .bram_en_o(bram_en_s), .bram_we_o(bram_we_s),
        .bram_addr_o(bram_addr_s), .bram_data_o(bram_wdata_s),
        .bram_data_i(bram_rdata_s)
    );

    always @(posedge clk_s) begin
        if (bram_en_s) begin
            if (bram_we_s == 4'b1111)
                mem_s[bram_addr_s] <= bram_wdata_s;
            else
                bram_rdata_s <= mem_s[bram_addr_s];
        end
    end

    initial begin
        sizes_s[0] = 784;
        sizes_s[1] = 512;
        sizes_s[2] = 256;
        sizes_s[3] = 128;
        sizes_s[4] = 64;

        expected_s[0] = 32'h40400000; //  3.0
        expected_s[1] = 32'h40b00000; //  5.5
        expected_s[2] = 32'h3f800000; //  1.0
        expected_s[3] = 32'h40000000; //  2.0
        expected_s[4] = 32'h40400000; //  3.0
        expected_s[5] = 32'h40800000; //  4.0
        expected_s[6] = 32'h40a00000; //  5.0
        expected_s[7] = 32'h40c00000; //  6.0

        repeat (4) @(negedge clk_s);
        rst_s = 0;

        for (int job = 0; job < 5; job++) begin
            n_s     = sizes_s[job];
            valid_s = (job == 4) ? 2 : 8;

            for (int addr = 0; addr < 8 + 9*n_s; addr++)
                mem_s[addr] = 32'h00000000;
            for (int lane = 0; lane < 8; lane++)
                mem_s[7168 + lane] = 32'hdeadbeef;

            mem_s[0] = 32'h40a00000; // biais 0 = 5
            mem_s[1] = 32'hbf000000; // biais 1 = -0.5
            for (int lane = 2; lane < valid_s; lane++)
                mem_s[lane] = expected_s[lane];

            // Premier terme et dernier terme. Les autres termes valent 0.
            mem_s[8] = 32'h40000000; // x[0] = 2
            mem_s[9] = 32'h40400000; // w[0][0] = 3
            mem_s[10] = 32'h3f800000; // w[0][1] = 1
            mem_s[8 + 9*(n_s-1)] = 32'hc0800000; // x[n-1] = -4
            mem_s[9 + 9*(n_s-1)] = 32'h40000000; // w[n-1][0] = 2
            mem_s[10 + 9*(n_s-1)] = 32'hbf800000; // w[n-1][1] = -1

            n_in_s  = n_s[9:0];
            n_out_s = valid_s[3:0];
            start_s = 1;
            @(negedge clk_s);
            start_s = 0;

            while (done_s !== 1'b1)
                @(negedge clk_s);

            if (busy_s !== 1'b0 || error_s !== 1'b0)
                $fatal(1, "Statut invalide n_in=%0d n_out=%0d", n_s, valid_s);
            for (int lane = 0; lane < 8; lane++) begin
                if (lane < valid_s) begin
                    if (mem_s[7168 + lane] !== expected_s[lane])
                        $fatal(1, "n_in=%0d y[%0d]=%h, attendu %h",
                               n_s, lane, mem_s[7168 + lane], expected_s[lane]);
                end else if (mem_s[7168 + lane] !== 32'hdeadbeef) begin
                    $fatal(1, "Ecriture hors du groupe actif : y[%0d]", lane);
                end
            end
            $display("OK : %0d entrees, %0d sorties", n_s, valid_s);
        end

        $display("PASS dense_tile_f32");
        $finish;
    end

    initial begin
        #5_000_000;
        $fatal(1, "Timeout dense_tile_f32");
    end
endmodule
