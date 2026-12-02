module neuron_f32 (
    input  logic        clk_i,
    input  logic        rst_i,
    input  logic        start_i,
    input  logic [31:0] bias_i,

    input  logic        in_valid_i,
    output logic        in_ready_o,
    input  logic        in_last_i,
    input  logic [31:0] x_i,
    input  logic [31:0] w_i,

    output logic        done_o,
    output logic [31:0] result_o
);
    typedef enum logic [2:0] {
        IDLE, READ_TERM, WAIT_PRODUCT, WAIT_SUM, SEND_BIAS, WAIT_RESULT
    } state_t;

    state_t state_s;
    logic [31:0] sum_s, bias_reg_s;
    logic last_term_s;

    logic mul_in_valid_s, mul_out_valid_s;
    logic [31:0] product_s;
    logic add_in_valid_s, add_out_valid_s;
    logic [31:0] add_b_s, add_result_s;

    assign in_ready_o = !rst_i && (state_s == READ_TERM);
    assign mul_in_valid_s = in_valid_i && in_ready_o;

    assign add_in_valid_s = !rst_i && (
        (state_s == WAIT_PRODUCT && mul_out_valid_s)
        || state_s == SEND_BIAS
    );
    assign add_b_s = (state_s == SEND_BIAS) ? bias_reg_s : product_s;

    fp_mul_f32 mul (
        .aclk(clk_i),
        .s_axis_a_tvalid(mul_in_valid_s),
        .s_axis_a_tdata(x_i),
        .s_axis_b_tvalid(mul_in_valid_s),
        .s_axis_b_tdata(w_i),
        .m_axis_result_tvalid(mul_out_valid_s),
        .m_axis_result_tdata(product_s)
    );

    fp_add_f32 add (
        .aclk(clk_i),
        .s_axis_a_tvalid(add_in_valid_s),
        .s_axis_a_tdata(sum_s),
        .s_axis_b_tvalid(add_in_valid_s),
        .s_axis_b_tdata(add_b_s),
        .m_axis_result_tvalid(add_out_valid_s),
        .m_axis_result_tdata(add_result_s)
    );

    always_ff @(posedge clk_i) begin
        if (rst_i) begin
            state_s     <= IDLE;
            sum_s       <= '0;
            bias_reg_s  <= '0;
            last_term_s <= 1'b0;
            result_o    <= '0;
            done_o      <= 1'b0;
        end else begin
            done_o <= 1'b0;
            case (state_s)
                IDLE: if (start_i) begin
                    sum_s      <= '0; // +0.0 en F32
                    bias_reg_s <= bias_i;
                    state_s    <= READ_TERM;
                end

                READ_TERM: if (mul_in_valid_s) begin
                    last_term_s <= in_last_i;
                    state_s     <= WAIT_PRODUCT;
                end

                WAIT_PRODUCT: if (mul_out_valid_s)
                    state_s <= WAIT_SUM;

                WAIT_SUM: if (add_out_valid_s) begin
                    sum_s   <= add_result_s;
                    state_s <= last_term_s ? SEND_BIAS : READ_TERM;
                end

                SEND_BIAS: state_s <= WAIT_RESULT;

                WAIT_RESULT: if (add_out_valid_s) begin
                    result_o <= add_result_s;
                    done_o   <= 1'b1;
                    state_s  <= IDLE;
                end

                default: state_s <= IDLE;
            endcase
        end
    end
endmodule