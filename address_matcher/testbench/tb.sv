`timescale 1ns/1ps

module tb_i2c_addr_match;

logic [7:0] rx_byte;
logic [6:0] own_addr;
logic addr_match;

int pass_cnt = 0;
int fail_cnt = 0;

i2c_addr_match dut (
.rx_byte (rx_byte),
.own_addr (own_addr),
.addr_match (addr_match)
);

always @(own_addr) begin
if (!$isunknown(own_addr) && (own_addr < 7'h08 || own_addr > 7'h77))
$error("own_addr %h is outside the usable range 0x08 to 0x77", own_addr);
end

task automatic check(input logic expected, input string name);
#10;
if (addr_match === expected) begin
pass_cnt++;
$display("[PASS] %-34s rx_byte=%08b own_addr=%07b addr_match=%b",
name, rx_byte, own_addr, addr_match);
end
else begin
fail_cnt++;
$error("[FAIL] %s: rx_byte=%08b own_addr=%07b expected=%b got=%b",
name, rx_byte, own_addr, expected, addr_match);
end
endtask

initial begin

own_addr = 7'h2A;
rx_byte = {7'h2A, 1'b0};
check(1'b1, "T1  own addr, write");

rx_byte = {7'h2A, 1'b1};
check(1'b1, "T2  own addr, read");

for (int i = 0; i < 7; i++) begin
rx_byte = {(7'h2A ^ (7'b1 << i)), 1'b0};
check(1'b0, $sformatf("T%0d  bit%0d flipped, write", i + 3, i));
end

for (int i = 0; i < 7; i++) begin
rx_byte = {(7'h2A ^ (7'b1 << i)), 1'b1};
check(1'b0, $sformatf("T10 bit%0d flipped, read", i));
end

rx_byte = {7'h00, 1'b0};
check(1'b0, "T11 general call 0x00");

rx_byte = {7'h7F, 1'b0};
check(1'b0, "T12 reserved 0x7F");

own_addr = 7'h08;
rx_byte = {7'h08, 1'b0};
check(1'b1, "T13 own=0x08, write");
rx_byte = {7'h08, 1'b1};
check(1'b1, "T13 own=0x08, read");

own_addr = 7'h77;
rx_byte = {7'h77, 1'b0};
check(1'b1, "T14 own=0x77, write");
rx_byte = {7'h77, 1'b1};
check(1'b1, "T14 own=0x77, read");

own_addr = 7'h2A;
rx_byte = {7'h2A, 1'b0};
check(1'b1, "T15 own=0x2A, rx held");
own_addr = 7'h2B;
check(1'b0, "T15 own_addr -> 0x2B, output follows");
own_addr = 7'h2A;
check(1'b1, "T15 own_addr -> 0x2A, output follows");

own_addr = 7'h2A;
rx_byte = 8'bxxxx_xxxx;
check(1'bx, "EXTRA X on rx_byte gives X");

$display("======== SUMMARY ========");
$display("PASS = %0d | FAIL = %0d", pass_cnt, fail_cnt);
if (fail_cnt == 0) $display(">>>> SIMULATION PASSED <<<<");
else $display(">>>> SIMULATION FAILED <<<<");
$finish;

end

endmodule
