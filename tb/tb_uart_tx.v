`timescale 1ns/1ps
// tb_uart_tx.v - uart_tx testbench'i
// tick16 üreteci testbench içinde: her 4 saat darbesinde bir tick (gerçek baud_gen yerine).
// Bir bit = 16 tick = 64 saat darbesi = 640 ns. Hat, bitlerin ORTASINDAN örneklenir.

module tb_uart_tx;
    localparam BIT  = 640;    // ns, bir bit süresi
    localparam HALF = 320;    // ns, yarım bit

    reg clk = 0, rst = 1, tx_start = 0;
    reg  [7:0] tx_data = 0;
    wire tx, tx_busy, tx_done;
    integer errors = 0, n;

    // tick16 üreteci: 4 saatte bir darbe
    reg [1:0] div = 0;
    wire tick16 = (div == 2'd3);
    always @(posedge clk) div <= div + 2'd1;

    uart_tx dut (.clk(clk), .rst(rst), .tick16(tick16), .tx_start(tx_start),
                 .tx_data(tx_data), .tx(tx), .tx_busy(tx_busy), .tx_done(tx_done));

    always #5 clk = ~clk;

    task check(input ok, input [8*32-1:0] name);
        begin
            if (!ok) begin errors = errors + 1; $display("FAIL: %0s", name); end
            else $display("ok:   %0s", name);
        end
    endtask

    task send_byte(input [7:0] d);
        begin tx_data = d; tx_start = 1; @(posedge clk); #1; tx_start = 0; end
    endtask

    // Hattan bir frame'i örnekleyip beklenen bayt/parity ile karşılaştırır
    task check_frame(input [7:0] e, input [8*32-1:0] name);
        integer k;
        reg ok;
        begin
            ok = 1;
            @(negedge tx);                       // START bitinin başı
            #(HALF + 1);                         // START'ın ortası
            if (tx !== 1'b0)       ok = 0;       // START = 0
            if (tx_busy !== 1'b1)  ok = 0;       // gönderirken meşgul
            for (k = 0; k < 8; k = k + 1) begin  // veri bitleri, LSB önce
                #(BIT);
                if (tx !== e[k]) ok = 0;
            end
            #(BIT); if (tx !== ^e)   ok = 0;     // PARITY (even)
            #(BIT); if (tx !== 1'b1) ok = 0;     // STOP = 1
            n = 0;                               // tx_done darbesini bekle
            while (!tx_done && n < 100) begin @(posedge clk); #1; n = n + 1; end
            if (n >= 100)          ok = 0;       // done hiç gelmedi
            if (tx_busy !== 1'b0)  ok = 0;       // done'da artık meşgul değil
            check(ok, name);
        end
    endtask

    initial begin
        $dumpfile("tb_uart_tx.vcd"); $dumpvars(0, tb_uart_tx);
        repeat (3) @(posedge clk); #1 rst = 0;

        check(tx === 1'b1 && tx_busy === 1'b0, "1 reset sonrasi bosta, hat 1");

        // Test 2: farklı baytlar (parity 0 ve 1 durumları, uç değerler)
        send_byte("A");  check_frame("A",  "2 frame 'A' (parity 0)");
        send_byte("B");  check_frame("B",  "2 frame 'B' (parity 0)");
        send_byte("C");  check_frame("C",  "2 frame 'C' (parity 1)");
        send_byte(8'h00); check_frame(8'h00, "2 frame 0x00");
        send_byte(8'hFF); check_frame(8'hFF, "2 frame 0xFF");

        // Test 3: mesgulken gelen tx_start yok sayılmalı, ve tx_data değişse de
        // gönderilen bayt bozulmamalı (data_reg kopyası)
        fork
            begin send_byte("A"); check_frame("A", "3 mesgulken data degisti: A"); end
            begin repeat (100) @(posedge clk); send_byte("Z"); end
        join
        repeat (1000) @(posedge clk); #1;
        check(tx === 1'b1 && tx_busy === 1'b0, "3 fazladan frame cikmadi");

        // Test 4: sonrasında normal gönderim devam ediyor
        send_byte("B");  check_frame("B", "4 sonra 'B' normal");

        if (errors == 0) $display("TUM TESTLER GECTI");
        else             $display("HATA SAYISI: %0d", errors);
        $finish;
    end
endmodule
