`timescale 1ns/1ps

module dense_mnist_f32 (
    input  logic        clk_i,
    input  logic        rst_i,
    input  logic        start_i,

    output logic [9:0]  x_addr_o,
    output logic [18:0] w_addr_o,
    output logic [8:0]  y_idx_o,

    input  logic [31:0] x_i,
    input  logic [31:0] w_i,
    input  logic [31:0] bias_i,

    output logic [31:0] y_o,
    output logic        y_valid_o,
    output logic        done_o
);

    typedef enum logic [2:0] {
        IDLE,
        READ_BIAS,
        START_NEURON,
        READ_TERM,
        SEND_TERMS,
        WAIT_NEURON
    } state_t;

    state_t state_s;

    logic [9:0] input_idx_s;
    logic [8:0] output_idx_s;

    logic neuron_start_s, neuron_done_s;
    logic term_valid_s, term_ready_s, term_last_s;

    assign x_addr_o = input_idx_s;
    assign y_idx_o  = output_idx_s;

    // W[entrée][sortie] : adresse = entrée * 512 + sortie.
    assign w_addr_o = {input_idx_s, output_idx_s};

    assign neuron_start_s = (state_s == START_NEURON);
    assign term_valid_s   = (state_s == SEND_TERMS);
    assign term_last_s    = (input_idx_s == 10'd783);

    assign y_valid_o = (state_s == WAIT_NEURON) && neuron_done_s;
    assign done_o    = y_valid_o && (output_idx_s == 9'd511);

    neuron_f32 neuron (
        .clk_i(clk_i),
        .rst_i(rst_i),
        .start_i(neuron_start_s),
        .bias_i(bias_i),
        .x_i(x_i),
        .w_i(w_i),
        .in_valid_i(term_valid_s),
        .in_ready_o(term_ready_s),
        .in_last_i(term_last_s),
        .done_o(neuron_done_s),
        .result_o(y_o)
    );

    always_ff @(posedge clk_i) begin
        if (rst_i) begin
            state_s      <= IDLE;
            input_idx_s  <= 10'd0;
            output_idx_s <= 9'd0;
        end else begin
            case (state_s)
                IDLE: if (start_i) begin
                    input_idx_s  <= 10'd0;
                    output_idx_s <= 9'd0;
                    state_s      <= READ_BIAS;
                end

                READ_BIAS:    state_s <= START_NEURON;
                START_NEURON: state_s <= READ_TERM;
                READ_TERM:    state_s <= SEND_TERMS;

                SEND_TERMS: if (term_ready_s) begin
                    if (term_last_s) begin
                        state_s <= WAIT_NEURON;
                    end else begin
                        input_idx_s <= input_idx_s + 10'd1;
                        state_s     <= READ_TERM;
                    end
                end

                WAIT_NEURON: if (neuron_done_s) begin
                    if (done_o) begin
                        state_s <= IDLE;
                    end else begin
                        input_idx_s  <= 10'd0;
                        output_idx_s <= output_idx_s + 9'd1;
                        state_s      <= READ_BIAS;
                    end
                end

                default: state_s <= IDLE;
            endcase
        end
    end

endmodule