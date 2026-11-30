`timescale 1ns/1ps
// tb_tx_fifo.v - tx_fifo için kendi kendini kontrol eden testbench
module tb_tx_fifo;
    reg clk = 0, rst = 1, wr_en = 0, rd_en = 0;
    reg  [7:0] wr_data = 0;
    wire [7:0] rd_data;
    wire full, empty;
    integer i, errors = 0;

    tx_fifo dut (.clk(clk), .rst(rst), .wr_en(wr_en), .wr_data(wr_data),
                 .rd_en(rd_en), .rd_data(rd_data), .full(full), .empty(empty));

    always #5 clk = ~clk;   // 10 ns periyot

    task write_byte(input [7:0] d);
        begin wr_data = d; wr_en = 1; @(posedge clk); #1; wr_en = 0; end
    endtask

    task read_byte;
        begin rd_en = 1; @(posedge clk); #1; rd_en = 0; end
    endtask

    task check(input ok, input [8*32-1:0] name);
        begin
            if (!ok) begin errors = errors + 1; $display("FAIL: %0s", name); end
            else $display("ok:   %0s", name);
        end
    endtask

    initial begin
        $dumpfile("tb.vcd"); $dumpvars(0, tb_tx_fifo);
        repeat (2) @(posedge clk); #1 rst = 0;

        // Senaryo 1: reset sonrası
        check(empty && !full, "1 reset: bos");

        // Senaryo 2: sira korunuyor mu
        write_byte("A"); write_byte("B"); write_byte("C");
        check(rd_data === "A", "2 ilk bayt A");
        read_byte; check(rd_data === "B", "2 ikinci bayt B");
        read_byte; check(rd_data === "C", "2 ucuncu bayt C");
        read_byte; check(empty, "2 uc okumadan sonra bos");

        // Senaryo 3: doluluk
        for (i = 0; i < 8; i = i + 1) write_byte(i);
        check(full, "3 sekiz bayt: dolu");

        // Senaryo 4: dolu kuyruga 9. bayt yok sayilmali
        write_byte(8'hEE);
        check(full && rd_data === 8'd0, "4 9. bayt yok sayildi");
        for (i = 0; i < 8; i = i + 1) begin
            if (rd_data !== i) begin errors = errors + 1; $display("FAIL: 4 sira, i=%0d", i); end
            read_byte;
        end
        check(empty, "4 sekiz okumadan sonra bos");

        // Senaryo 5: bosken okuma bir sey bozmamali
        read_byte;
        check(empty, "5 bosken okuma: bos kaldi");
        write_byte("Z");
        check(rd_data === "Z" && !empty, "5 sonra yazma calisti");

        if (errors == 0) $display("TUM TESTLER GECTI");
        else             $display("HATA SAYISI: %0d", errors);
        $finish;
    end
endmodule
