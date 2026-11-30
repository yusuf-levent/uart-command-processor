// tx_packetizer.v
// Komutu paket haline getirip tx_fifo'ya yazar: [0x7E] [UZUNLUK] [VERI...] [CRC]
// CRC, Kisi 1'in crc8 modulu ile hesaplanir (CRC-8/SMBUS: poly 0x07, init 0x00).
//
// CRC_COVER_LEN = 1 : CRC, UZUNLUK + VERI baytlarini kapsar (varsayilan, onerilen)
// CRC_COVER_LEN = 0 : CRC sadece VERI baytlarini kapsar
// ONEMLI: Alici tarafi (rx_parser) ayni kurali kullanmali!
//
// data_len 1 ya da 2 olmali (komutlar: 'A' gibi tek bayt, 'L'+rakam gibi iki bayt).

module tx_packetizer #(
    parameter CRC_COVER_LEN = 1
) (
    input  wire       clk,
    input  wire       rst,
    input  wire       pkt_start,    // 1 saat darbesi: paketi kur
    input  wire [1:0] data_len,     // 1 ya da 2 veri bayti
    input  wire [7:0] data0,
    input  wire [7:0] data1,
    input  wire       full,         // tx_fifo dolu bayragi
    output reg        wr_en,        // tx_fifo'ya yazma istegi
    output reg  [7:0] wr_data,
    output wire       busy,         // IDLE disinda 1
    output reg        done          // paket FIFO'ya yazilinca 1 saat darbesi
);

    localparam IDLE       = 3'd0,
               SEND_START = 3'd1,
               SEND_LEN   = 3'd2,
               SEND_DATA  = 3'd3,
               SEND_CRC   = 3'd4;

    reg [2:0] state;
    reg [1:0] idx;                  // hangi veri bayti
    reg [1:0] len_reg;
    reg [7:0] d0_reg, d1_reg;       // paket kurulurken sabit kalan kopyalar

    assign busy = (state != IDLE);

    // ---- CRC: yazilan her bayt (kapsama giriyorsa) crc8'e beslenir ----
    wire       crc_len_wr  = (state == SEND_LEN)  && !full;
    wire       crc_data_wr = (state == SEND_DATA) && !full;
    wire       crc_init    = (CRC_COVER_LEN != 0) ? (state == SEND_LEN)
                                                  : (state == SEND_DATA && idx == 2'd0);
    wire       crc_en      = (CRC_COVER_LEN != 0) ? (crc_len_wr || crc_data_wr)
                                                  : crc_data_wr;
    wire [7:0] crc_value;

    crc8 u_crc8 (
        .clk      (clk),
        .rst      (rst),
        .crc_init (crc_init),
        .crc_en   (crc_en),
        .data_in  (wr_data),        // o anda FIFO'ya yazilan bayt
        .crc_out  (crc_value)
    );

    // Hangi bayt yazilacak: durumdan belli. Yazma sadece FIFO dolu degilse olur.
    always @(*) begin
        wr_en   = 1'b0;
        wr_data = 8'h00;
        case (state)
            SEND_START: begin wr_data = 8'h7E;           wr_en = !full; end
            SEND_LEN:   begin wr_data = {6'd0, len_reg}; wr_en = !full; end
            SEND_DATA:  begin wr_data = (idx == 2'd0) ? d0_reg : d1_reg; wr_en = !full; end
            SEND_CRC:   begin wr_data = crc_value;       wr_en = !full; end
            default: ;
        endcase
    end

    // Durum sadece bayt gercekten yazildiginda (!full) ilerler
    always @(posedge clk) begin
        if (rst) begin
            state   <= IDLE;
            idx     <= 2'd0;
            len_reg <= 2'd0;
            d0_reg  <= 8'd0;
            d1_reg  <= 8'd0;
            done    <= 1'b0;
        end else begin
            done <= 1'b0;
            case (state)
                IDLE: if (pkt_start) begin
                    len_reg <= data_len;
                    d0_reg  <= data0;
                    d1_reg  <= data1;
                    idx     <= 2'd0;
                    state   <= SEND_START;
                end

                SEND_START: if (!full) state <= SEND_LEN;

                SEND_LEN:   if (!full) state <= SEND_DATA;

                SEND_DATA:  if (!full) begin
                    if (idx == len_reg - 2'd1)
                        state <= SEND_CRC;
                    else
                        idx <= idx + 2'd1;
                end

                SEND_CRC:   if (!full) begin
                    state <= IDLE;
                    done  <= 1'b1;
                end

                default: state <= IDLE;
            endcase
        end
    end

endmodule