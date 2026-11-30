// tx_fifo.v
// 8 derinlikli, 8 bit genişliğinde FIFO (ilk giren ilk çıkar)
// rd_data her zaman mem[rd_ptr]'ı gösterir; rd_en "aldım, sonrakine geç" demektir.

module tx_fifo (
    input  wire       clk,
    input  wire       rst,
    input  wire       wr_en,     // yazma isteği
    input  wire [7:0] wr_data,
    input  wire       rd_en,     // okuma isteği (bayt alındı)
    output wire [7:0] rd_data,   // sıradaki bayt
    output wire       full,
    output wire       empty
);

    reg [7:0] mem [0:7];
    reg [2:0] wr_ptr;            // 3 bit: 7'den sonra kendiliğinden 0'a döner
    reg [2:0] rd_ptr;
    reg [3:0] count;             // 0-8

    assign full    = (count == 4'd8);
    assign empty   = (count == 4'd0);
    assign rd_data = mem[rd_ptr];

    // Dolu kuyruğa yazma ve boş kuyruktan okuma yok sayılır
    wire do_wr = wr_en && !full;
    wire do_rd = rd_en && !empty;

    always @(posedge clk) begin
        if (rst) begin
            wr_ptr <= 3'd0;
            rd_ptr <= 3'd0;
            count  <= 4'd0;
        end else begin
            if (do_wr) begin
                mem[wr_ptr] <= wr_data;
                wr_ptr      <= wr_ptr + 3'd1;
            end
            if (do_rd)
                rd_ptr <= rd_ptr + 3'd1;

            case ({do_wr, do_rd})
                2'b10:   count <= count + 4'd1;   // sadece yazma
                2'b01:   count <= count - 4'd1;   // sadece okuma
                default: ;                        // 00 ya da 11: değişmez
            endcase
        end
    end

endmodule
