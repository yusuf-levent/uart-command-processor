// Kişi 1 - Tüm Modülleri Birbirine Bağlayan Ana Modül (Faz 2: FIFO + Paket + CRC-8)
module uart_top #(
    parameter CLK_FREQ  = 50_000_000,
    parameter BAUD_RATE = 115200
) (
    input  wire clk,
    input  wire rst_n,
    input  wire rx,
    output wire tx
);

    localparam integer DIVISOR = CLK_FREQ / (16 * BAUD_RATE);

    // Dış aktif-düşük reset (rst_n) -> iç aktif-yüksek reset (rst)
    wire rst = ~rst_n;

    // Baud rate
    wire       tick16;

    // UART RX -> RX FIFO -> RX Parser
    wire [7:0] rx_byte;
    wire       rx_byte_valid;
    wire       rx_err;
    wire [7:0] rx_fifo_data;
    wire       rx_fifo_full;
    wire       rx_fifo_empty;
    wire       rx_fifo_rd_en;

    // RX Parser -> CMD FSM
    wire [7:0] pkt_cmd;
    wire [7:0] pkt_len;
    wire       pkt_valid;
    wire       pkt_err;

    // CMD FSM <-> Flight FSM
    wire       cmd_exec;
    wire [7:0] cmd_out;
    wire       flight_ok;

    // CMD FSM -> TX Packetizer -> TX FIFO -> UART TX
    wire       pkt_start;
    wire [7:0] pkt_data;
    wire       pkt_busy;
    wire       tx_fifo_wr_en;
    wire [7:0] tx_fifo_wr_data;
    wire       tx_fifo_full;
    wire       tx_fifo_empty;
    wire [7:0] tx_fifo_data;
    wire       tx_fifo_rd_en;
    wire       tx_start;
    wire       tx_busy;
    wire       tx_done;

    // TX FIFO (FWFT) -> UART TX köprüsü:
    // FIFO boş değilse ve UART TX meşgul değilse baş baytı aynı saatte başlatıp kuyruktan çek
    assign tx_start      = !tx_fifo_empty && !tx_busy;
    assign tx_fifo_rd_en = tx_start;

    // 1) Baud rate üreteci (16x oversampling tick)
    baud_gen #(
        .DIVISOR (DIVISOR)
    ) u_baud_gen (
        .clk    (clk),
        .rst    (rst),
        .tick16 (tick16)
    );

    // 2) UART alıcı (RX)
    uart_rx u_uart_rx (
        .clk      (clk),
        .rst      (rst),
        .rx       (rx),
        .tick16   (tick16),
        .rx_data  (rx_byte),
        .rx_valid (rx_byte_valid),
        .rx_err   (rx_err)
    );

    // 3) RX FIFO (8x8 FWFT)
    fifo u_rx_fifo (
        .clk     (clk),
        .rst     (rst),
        .wr_en   (rx_byte_valid && !rx_fifo_full),
        .wr_data (rx_byte),
        .rd_en   (rx_fifo_rd_en),
        .rd_data (rx_fifo_data),
        .full    (rx_fifo_full),
        .empty   (rx_fifo_empty)
    );

    // 4) Paket ayrıştırıcı + CRC-8 doğrulayıcı FSM
    rx_parser u_rx_parser (
        .clk        (clk),
        .rst        (rst),
        .tick16     (tick16),
        .rx_err     (rx_err),
        .fifo_data  (rx_fifo_data),
        .fifo_empty (rx_fifo_empty),
        .fifo_rd_en (rx_fifo_rd_en),
        .pkt_cmd    (pkt_cmd),
        .pkt_len    (pkt_len),
        .pkt_valid  (pkt_valid),
        .pkt_err    (pkt_err)
    );

    // 5) Komut çözümleyici FSM
    cmd_fsm u_cmd_fsm (
        .clk       (clk),
        .rst       (rst),
        .rx_data   (pkt_cmd),
        .pkt_len   (pkt_len),
        .rx_valid  (pkt_valid),
        .rx_err    (pkt_err),
        .tx_busy   (pkt_busy),
        .flight_ok (flight_ok),
        .cmd_exec  (cmd_exec),
        .cmd_out   (cmd_out),
        .tx_start  (pkt_start),
        .tx_data   (pkt_data)
    );

    // 6) Uçuş kontrol FSM
    flight_fsm u_flight_fsm (
        .clk       (clk),
        .rst       (rst),
        .cmd_exec  (cmd_exec),
        .cmd_in    (cmd_out),
        .flight_ok (flight_ok)
    );

    // 7) Cevap paketleyici + CRC-8 üretici FSM
    tx_packetizer u_tx_packetizer (
        .clk          (clk),
        .rst          (rst),
        .pkt_start    (pkt_start),
        .pkt_data     (pkt_data),
        .pkt_busy     (pkt_busy),
        .fifo_full    (tx_fifo_full),
        .fifo_wr_en   (tx_fifo_wr_en),
        .fifo_wr_data (tx_fifo_wr_data)
    );

    // 8) TX FIFO (8x8 FWFT)
    fifo u_tx_fifo (
        .clk     (clk),
        .rst     (rst),
        .wr_en   (tx_fifo_wr_en),
        .wr_data (tx_fifo_wr_data),
        .rd_en   (tx_fifo_rd_en),
        .rd_data (tx_fifo_data),
        .full    (tx_fifo_full),
        .empty   (tx_fifo_empty)
    );

    // 9) UART verici (TX)
    uart_tx u_uart_tx (
        .clk      (clk),
        .rst      (rst),
        .tick16   (tick16),
        .tx_start (tx_start),
        .tx_data  (tx_fifo_data),
        .tx       (tx),
        .tx_busy  (tx_busy),
        .tx_done  (tx_done)
    );

endmodule
