
module rx_parser #(
    parameter TIMEOUT_TICKS = 384
) (
    input  wire       clk,
    input  wire       rst,
    input  wire       tick16,
    input  wire       rx_err,

    input  wire [7:0] fifo_data,
    input  wire       fifo_empty,

    output reg        fifo_rd_en,

    output reg  [7:0] pkt_cmd,
    output reg  [7:0] pkt_len,
    output reg        pkt_valid,
    output reg        pkt_err
);

    // =========================================
    // 1. STATE DEFINITIONS
    // =========================================

    localparam WAIT_START = 3'd0;
    localparam READ_LEN   = 3'd1;
    localparam READ_DATA  = 3'd2;
    localparam READ_CRC   = 3'd3;
    localparam PKT_OK     = 3'd4;
    localparam PKT_ERR    = 3'd5;

    reg [2:0] state;

    // =========================================
    // 2. INTERNAL REGISTERS
    // =========================================

    reg [7:0] data_cnt;
    reg [31:0] timeout_cnt;

    wire [7:0] crc_out;
    wire crc_init;
    wire crc_en;

    // =========================================
    // 3. CRC CONTROL
    // =========================================

    assign crc_init =
        (state == WAIT_START) &&
        (!fifo_empty) &&
        (!rx_err) &&
        (fifo_data == 8'h7E);

    assign crc_en =
        (!fifo_empty) &&
        (!rx_err) &&
        ((state == READ_LEN) || (state == READ_DATA));

    // CRC-8 module from teammate
    crc8 crc_inst (
        .clk      (clk),
        .rst      (rst),
        .crc_init (crc_init),
        .crc_en   (crc_en),
        .data_in  (fifo_data),
        .crc_out  (crc_out)
    );

    // =========================================
    // 4. FIFO READ CONTROL
    // =========================================

    always @(*) begin
        fifo_rd_en = 1'b0;

        if (!fifo_empty && !rx_err) begin
            case (state)
                WAIT_START,
                READ_LEN,
                READ_DATA,
                READ_CRC:
                    fifo_rd_en = 1'b1;

                default:
                    fifo_rd_en = 1'b0;
            endcase
        end
    end

    // =========================================
    // 5. MAIN FSM
    // =========================================

    always @(posedge clk) begin

        if (rst) begin
            state       <= WAIT_START;
            pkt_cmd     <= 8'h00;
            pkt_len     <= 8'h00;
            pkt_valid   <= 1'b0;
            pkt_err     <= 1'b0;
            data_cnt    <= 8'd0;
            timeout_cnt <= 32'd0;
        end

        else begin

            // Output pulses are one clock cycle
            pkt_valid <= 1'b0;
            pkt_err   <= 1'b0;

            // RX error has priority in every state
            // except PKT_ERR itself.
            if (rx_err && (state != PKT_ERR)) begin
                state       <= PKT_ERR;
                timeout_cnt <= 32'd0;
            end

            else begin

                case (state)

                    // =================================
                    // WAIT_START
                    // =================================

                    WAIT_START: begin

                        timeout_cnt <= 32'd0;

                        if (!fifo_empty) begin

                            if (fifo_data == 8'h7E) begin
                                state <= READ_LEN;
                            end

                        end
                    end

                    // =================================
                    // READ_LEN
                    // =================================

                    READ_LEN: begin

                        if (!fifo_empty) begin

                            timeout_cnt <= 32'd0;

                            if ((fifo_data >= 8'd1) &&
                                (fifo_data <= 8'd4)) begin

                                pkt_len  <= fifo_data;
                                data_cnt <= 8'd0;

                                state <= READ_DATA;

                            end

                            else begin
                                state <= PKT_ERR;
                            end
                        end

                        else if (tick16) begin

                            if (timeout_cnt >= TIMEOUT_TICKS - 1) begin
                                state <= PKT_ERR;
                                timeout_cnt <= 32'd0;
                            end

                            else begin
                                timeout_cnt <= timeout_cnt + 1'b1;
                            end
                        end
                    end

                    // =================================
                    // READ_DATA
                    // =================================

                    READ_DATA: begin

                        if (!fifo_empty) begin

                            timeout_cnt <= 32'd0;

                            // First data byte is the command
                            if (data_cnt == 8'd0) begin
                                pkt_cmd <= fifo_data;
                            end

                            if (data_cnt == pkt_len - 1'b1) begin
                                state <= READ_CRC;
                            end

                            else begin
                                data_cnt <= data_cnt + 1'b1;
                            end
                        end

                        else if (tick16) begin

                            if (timeout_cnt >= TIMEOUT_TICKS - 1) begin
                                state <= PKT_ERR;
                                timeout_cnt <= 32'd0;
                            end

                            else begin
                                timeout_cnt <= timeout_cnt + 1'b1;
                            end
                        end
                    end

                    // =================================
                    // READ_CRC
                    // =================================

                    READ_CRC: begin

                        if (!fifo_empty) begin

                            timeout_cnt <= 32'd0;

                            if (fifo_data == crc_out) begin
                                state <= PKT_OK;
                            end

                            else begin
                                state <= PKT_ERR;
                            end
                        end

                        else if (tick16) begin

                            if (timeout_cnt >= TIMEOUT_TICKS - 1) begin
                                state <= PKT_ERR;
                                timeout_cnt <= 32'd0;
                            end

                            else begin
                                timeout_cnt <= timeout_cnt + 1'b1;
                            end
                        end
                    end

                    // =================================
                    // PKT_OK
                    // =================================

                    PKT_OK: begin

                        pkt_valid <= 1'b1;
                        state <= WAIT_START;

                    end

                    // =================================
                    // PKT_ERR
                    // =================================

                    PKT_ERR: begin

                        pkt_err <= 1'b1;
                        state <= WAIT_START;

                    end

                    // =================================
                    // DEFAULT
                    // =================================

                    default: begin
                        state <= WAIT_START;
                        timeout_cnt <= 32'd0;
                    end

                endcase
            end
        end
    end

endmodule
