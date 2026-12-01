// tx_packetizer.v
// Cevap paketini kurup FIFO'ya yazar: [0x7E] [0x01] [pkt_data] [CRC8]
// LEN her zaman 1 (IHA protokolunde cevap paketleri tek bayt).
// CRC, crc8 modulu ile hesaplanir (CRC-8/SMBUS: poly 0x07, init 0x00).
//
// CRC_COVER_LEN = 1 : CRC, LEN + VERI baytlarini kapsar (varsayilan)
// CRC_COVER_LEN = 0 : CRC sadece VERI baytini kapsar
// ONEMLI: Alici tarafi (rx_parser) ayni kurali kullanmali!

module tx_packetizer #(
    parameter CRC_COVER_LEN = 1
) (
    input  wire       clk,
    input  wire       rst,
    input  wire       pkt_start,        // 1 saat darbesi: paketi kur
    input  wire [7:0] pkt_data,         // tek veri bayti
    output wire       pkt_busy,         // IDLE disinda 1
    input  wire       fifo_full,        // FIFO dolu bayragi
    output reg        fifo_wr_en,       // FIFO'ya yazma istegi
    output reg  [7:0] fifo_wr_data
);

    localparam IDLE       = 3'd0,
               SEND_START = 3'd1,
               SEND_LEN   = 3'd2,
               SEND_DATA  = 3'd3,
               SEND_CRC   = 3'd4;

    localparam [7:0] LEN = 8'h01;       // sabit uzunluk

    reg [2:0] state;
    reg [7:0] data_reg;                 // paket kurulurken sabit kalan kopya

    assign pkt_busy = (state != IDLE);

    // ---- CRC: yazilan her bayt (kapsama giriyorsa) crc8'e beslenir ----
    wire       crc_init = (CRC_COVER_LEN != 0) ? (state == SEND_LEN) : (state == SEND_DATA);
    wire       crc_en   = (CRC_COVER_LEN != 0) ? ((state == SEND_LEN || state == SEND_DATA) && !fifo_full)
                                               : ((state == SEND_DATA) && !fifo_full);
    wire [7:0] crc_value;

    crc8 u_crc8 (
        .clk(clk), .rst(rst),
        .crc_init(crc_init), .crc_en(crc_en),
        .data_in(fifo_wr_data),         // o anda FIFO'ya yazilan bayt
        .crc_out(crc_value)
    );

    // Hangi bayt yazilacak: durumdan belli. Yazma sadece FIFO dolu degilse olur.
    always @(*) begin
        fifo_wr_en   = 1'b0;
        fifo_wr_data = 8'h00;
        case (state)
            SEND_START: begin fifo_wr_data = 8'h7E;      fifo_wr_en = !fifo_full; end
            SEND_LEN:   begin fifo_wr_data = LEN;        fifo_wr_en = !fifo_full; end
            SEND_DATA:  begin fifo_wr_data = data_reg;   fifo_wr_en = !fifo_full; end
            SEND_CRC:   begin fifo_wr_data = crc_value;  fifo_wr_en = !fifo_full; end
            default: ;
        endcase
    end

    // Durum sadece bayt gercekten yazildiginda (!fifo_full) ilerler
    always @(posedge clk) begin
        if (rst) begin
            state    <= IDLE;
            data_reg <= 8'd0;
        end else begin
            case (state)
                IDLE:       if (pkt_start) begin data_reg <= pkt_data; state <= SEND_START; end
                SEND_START: if (!fifo_full) state <= SEND_LEN;
                SEND_LEN:   if (!fifo_full) state <= SEND_DATA;
                SEND_DATA:  if (!fifo_full) state <= SEND_CRC;
                SEND_CRC:   if (!fifo_full) state <= IDLE;
                default:    state <= IDLE;
            endcase
        end
    end

endmodule
