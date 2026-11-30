`timescale 1ns/1ps
// tb_tx_packetizer.v - tx_packetizer + tx_fifo birlikte test edilir
module tb_tx_packetizer;
    reg clk = 0, rst = 1, pkt_start = 0, rd_en = 0;
    reg  [1:0] data_len = 0;
    reg  [7:0] data0 = 0, data1 = 0;
    wire [7:0] crc_value = 8'hAB;          // sahte CRC
    wire       wr_en, busy, done, full, empty;
    wire [7:0] wr_data, rd_data;
    integer i, n, errors = 0;
    reg done_seen = 0;
    reg [7:0] exp [0:9];

    tx_packetizer dut (.clk(clk), .rst(rst), .pkt_start(pkt_start), .data_len(data_len),
                       .data0(data0), .data1(data1), .crc_value(crc_value), .full(full),
                       .wr_en(wr_en), .wr_data(wr_data), .busy(busy), .done(done));
    tx_fifo fifo (.clk(clk), .rst(rst), .wr_en(wr_en), .wr_data(wr_data),
                  .rd_en(rd_en), .rd_data(rd_data), .full(full), .empty(empty));

    always #5 clk = ~clk;
    always @(posedge clk) if (done) done_seen <= 1;

    task check(input ok, input [8*32-1:0] name);
        begin
            if (!ok) begin errors = errors + 1; $display("FAIL: %0s", name); end
            else $display("ok:   %0s", name);
        end
    endtask

    task send_pkt(input [1:0] l, input [7:0] a, input [7:0] b);
        begin data_len = l; data0 = a; data1 = b; pkt_start = 1; @(posedge clk); #1; pkt_start = 0; end
    endtask

    task wait_done;
        begin
            n = 0;
            while (!done && n < 100) begin @(posedge clk); #1; n = n + 1; end
            if (n >= 100) begin errors = errors + 1; $display("FAIL: zaman asimi"); end
        end
    endtask

    task read_byte;
        begin rd_en = 1; @(posedge clk); #1; rd_en = 0; end
    endtask

    task expect_byte(input [7:0] e, input [8*32-1:0] name);
        begin check(rd_data === e, name); read_byte; end
    endtask

    initial begin
        $dumpfile("tb_pkt.vcd"); $dumpvars(0, tb_tx_packetizer);
        repeat (2) @(posedge clk); #1 rst = 0;

        // Test 1: 'A' paketi -> 7E 01 41 AB
        send_pkt(2'd1, "A", 8'h00); wait_done;
        expect_byte(8'h7E, "1 baslangic 7E");
        expect_byte(8'h01, "1 uzunluk 01");
        expect_byte(8'h41, "1 veri A");
        expect_byte(8'hAB, "1 crc");
        check(empty && !busy, "1 paket bitti, fifo bos");

        // Test 2: 'L','3' paketi -> 7E 02 4C 33 AB
        send_pkt(2'd2, "L", "3"); wait_done;
        expect_byte(8'h7E, "2 baslangic 7E");
        expect_byte(8'h02, "2 uzunluk 02");
        expect_byte("L",   "2 veri L");
        expect_byte("3",   "2 veri 3");
        expect_byte(8'hAB, "2 crc");
        check(empty, "2 fifo bos");

        // Test 3: FIFO dolunca paketleyici beklemeli, bayt kaybolmamali
        exp[0]=8'h7E; exp[1]=8'h02; exp[2]="L"; exp[3]="3"; exp[4]=8'hAB;
        exp[5]=8'h7E; exp[6]=8'h02; exp[7]="L"; exp[8]="3"; exp[9]=8'hAB;
        send_pkt(2'd2, "L", "3"); wait_done;        // 5 bayt fifo'da
        @(posedge clk); #1; done_seen = 0;           // ilk paketin done darbesi gecsin
        send_pkt(2'd2, "L", "3");                    // ikinci paket: 3 bayt sigar
        repeat (20) @(posedge clk); #1;
        check(full && busy && !done_seen, "3 fifo dolu, paketleyici bekliyor");
        for (i = 0; i < 10; i = i + 1) begin
            n = 0;
            while (empty && n < 50) begin @(posedge clk); #1; n = n + 1; end
            if (rd_data !== exp[i]) begin errors = errors + 1; $display("FAIL: 3 sira i=%0d", i); end
            read_byte;
            repeat (3) @(posedge clk); #1;
        end
        check(done_seen && !busy && empty, "3 ikinci paket tamamlandi");

        if (errors == 0) $display("TUM TESTLER GECTI");
        else             $display("HATA SAYISI: %0d", errors);
        $finish;
    end
endmodule
