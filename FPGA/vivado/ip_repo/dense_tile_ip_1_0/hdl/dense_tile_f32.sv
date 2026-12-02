module dense_tile_f32 (
    input  logic        clk_i,
    input  logic        rst_i,
    input  logic        start_i,
    input  logic [9:0]  n_in_i,
    input  logic [3:0]  n_out_i,
    output logic        busy_o,
    output logic        done_o,
    output logic        error_o,

    // Native BRAM port: 8192 words, 32 bits, one-cycle read.
    output logic        bram_en_o,
    output logic [3:0]  bram_we_o,
    output logic [12:0] bram_addr_o,
    output logic [31:0] bram_data_o,
    input  logic [31:0] bram_data_i
);
    localparam logic [12:0] Y_BASE = 13'd7168; // 0x7000 in bytes

    typedef enum logic [2:0] {
        IDLE, LOAD_BIASES, START_NEURONS, LOAD_ROW,
        SEND_TERM, WAIT_RESULTS, STORE_RESULTS
    } state_t;

    state_t state_s;
    logic [9:0] n_in_s, input_idx_s;
    logic [3:0] n_out_s;
    logic [31:0] x_s;
    logic [31:0] bias_s [0:7];
    logic [31:0] weight_s [0:7];

    logic [12:0] read_addr_s;
    logic [3:0] slot_s, read_slot_s;
    logic read_en_s, read_pending_s;

    logic [2:0] result_idx_s;
    logic [31:0] result_s [0:7];
    logic [7:0] neuron_ready_s, neuron_done_s;
    logic neuron_start_s, term_valid_s, term_last_s;

    assign busy_o = (state_s != IDLE);
    assign neuron_start_s = (state_s == START_NEURONS);
    assign term_valid_s = (state_s == SEND_TERM) && (&neuron_ready_s);
    assign term_last_s = (input_idx_s == n_in_s - 10'd1);

    // Issue consecutive BRAM reads. Delay the slot by one clock
    // so it identifies the data returning from the memory.
    assign read_en_s = ((state_s == LOAD_BIASES) && (slot_s < 4'd8))
                     || ((state_s == LOAD_ROW) && (slot_s < 4'd9));

    assign bram_en_o = !rst_i && (read_en_s || state_s == STORE_RESULTS);
    assign bram_we_o = (!rst_i && state_s == STORE_RESULTS) ? 4'b1111 : 4'b0000;
    assign bram_addr_o = (state_s == STORE_RESULTS)
                       ? Y_BASE + {10'd0, result_idx_s} : read_addr_s;
    assign bram_data_o = result_s[result_idx_s];

    for (genvar lane = 0; lane < 8; lane++) begin : gen_neuron
        neuron_f32 neuron (
            .clk_i(clk_i), .rst_i(rst_i), .start_i(neuron_start_s),
            .bias_i(bias_s[lane]), .x_i(x_s), .w_i(weight_s[lane]),
            .in_valid_i(term_valid_s), .in_ready_o(neuron_ready_s[lane]),
            .in_last_i(term_last_s), .done_o(neuron_done_s[lane]),
            .result_o(result_s[lane])
        );
    end

    always_ff @(posedge clk_i) begin
        if (rst_i) begin
            state_s        <= IDLE;
            done_o         <= 1'b0;
            error_o        <= 1'b0;
            n_in_s         <= 10'd0;
            n_out_s        <= 4'd0;
            input_idx_s    <= 10'd0;
            result_idx_s   <= 3'd0;
            read_addr_s    <= 13'd0;
            slot_s         <= 4'd0;
            read_slot_s    <= 4'd0;
            read_pending_s <= 1'b0;
        end else begin
            read_pending_s <= read_en_s;
            if (read_en_s) begin
                read_slot_s <= slot_s;
                slot_s      <= slot_s + 4'd1;
                read_addr_s <= read_addr_s + 13'd1;
            end

            case (state_s)
                IDLE: if (start_i) begin
                    if (n_in_i < 10'd1 || n_in_i > 10'd784 ||
                        n_out_i < 4'd1 || n_out_i > 4'd8) begin
                        done_o  <= 1'b1;
                        error_o <= 1'b1;
                    end else begin
                        done_o       <= 1'b0;
                        error_o      <= 1'b0;
                        n_in_s       <= n_in_i;
                        n_out_s      <= n_out_i;
                        input_idx_s  <= 10'd0;
                        result_idx_s <= 3'd0;
                        read_addr_s  <= 13'd0;
                        slot_s       <= 4'd0;
                        state_s      <= LOAD_BIASES;
                    end
                end

                LOAD_BIASES: if (read_pending_s) begin
                    bias_s[read_slot_s[2:0]] <= bram_data_i;
                    if (read_slot_s == 4'd7) begin
                        slot_s  <= 4'd0;
                        state_s <= START_NEURONS;
                    end
                end

                START_NEURONS: state_s <= LOAD_ROW;

                LOAD_ROW: if (read_pending_s) begin
                    if (read_slot_s == 4'd0)
                        x_s <= bram_data_i;
                    else
                        weight_s[read_slot_s - 4'd1] <= bram_data_i;

                    if (read_slot_s == 4'd8) begin
                        slot_s  <= 4'd0;
                        state_s <= SEND_TERM;
                    end
                end

                SEND_TERM: if (term_valid_s) begin
                    if (term_last_s) begin
                        state_s <= WAIT_RESULTS;
                    end else begin
                        input_idx_s <= input_idx_s + 10'd1;
                        state_s     <= LOAD_ROW;
                    end
                end

                WAIT_RESULTS: if (&neuron_done_s)
                    state_s <= STORE_RESULTS;

                STORE_RESULTS: begin
                    if ({1'b0, result_idx_s} == n_out_s - 4'd1) begin
                        done_o  <= 1'b1;
                        state_s <= IDLE;
                    end else begin
                        result_idx_s <= result_idx_s + 3'd1;
                    end
                end

                default: state_s <= IDLE;
            endcase
        end
    end
endmodule
