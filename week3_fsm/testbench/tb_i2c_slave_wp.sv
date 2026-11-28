`timescale 1ns/1ps

module tb_i2c_slave_wp;

logic       clk = 0, rst_n = 0;
logic       scl = 1;
logic       sda_m_low = 0;
logic       addr_match = 1;
tri1        sda;
logic [7:0] p_data_out;
logic       busy;
logic [3:0] state_dbg;

assign sda = sda_m_low ? 1'b0 : 1'bz;

always #5 clk = ~clk;

i2c_slave_wp_top dut (
.clk(clk), .rst_n(rst_n), .scl(scl), .sda(sda),
.addr_match(addr_match),
.p_data_out(p_data_out), .busy(busy), .state_dbg(state_dbg)
);

localparam Q = 250;

int pass_cnt = 0, fail_cnt = 0;
logic ack;

task automatic i2c_start;
sda_m_low = 0; scl = 1; #Q;
sda_m_low = 1; #Q;
scl = 0; #Q;
endtask

task automatic i2c_send_byte(input logic [7:0] data, output logic ack);
for (int i = 7; i >= 0; i--) begin
sda_m_low = ~data[i];
#Q; scl = 1; #(2*Q); scl = 0; #Q;
end
sda_m_low = 0;
#Q; scl = 1; #Q;
ack = (sda === 1'b0);
#Q; scl = 0; #Q;
endtask

task automatic i2c_stop;
sda_m_low = 1; #Q;
scl = 1; #Q;
sda_m_low = 0; #Q;
endtask

task automatic i2c_send_bits(input logic [7:0] data, input int nbits);
for (int i = 7; i > 7 - nbits; i--) begin
sda_m_low = ~data[i];
#Q; scl = 1; #(2*Q); scl = 0; #Q;
end
endtask

task automatic check(input string name, input logic cond);
if (cond) begin pass_cnt++; $display("PASS: %s", name); end
else      begin fail_cnt++; $display("FAIL: %s", name); end
endtask

task automatic do_reset;
rst_n = 0; repeat (5) @(posedge clk);
rst_n = 1; repeat (5) @(posedge clk);
endtask

task automatic write_and_check(input logic [7:0] data);
logic a;
i2c_send_byte(data, a);
check($sformatf("byte %02h ACKed", data), a);
check($sformatf("p_data_out == %02h", data), p_data_out == data);
check("state DATA_RX", state_dbg == 4'd4);
endtask

initial begin
do_reset();

$display("--- Test 1: address write ---");
i2c_start();
i2c_send_byte({7'h50, 1'b0}, ack);
check("address ACKed", ack);
check("state DATA_RX", state_dbg == 4'd4);
check("address byte = A0", p_data_out == 8'hA0);
check("busy high", busy);

$display("--- Test 2: multi-byte write, then STOP ---");
write_and_check(8'hA5);
write_and_check(8'h3C);
write_and_check(8'hFF);
i2c_stop();
check("STOP -> IDLE", state_dbg == 4'd0);
check("busy low", !busy);
#(4*Q);

$display("--- Test 3: repeated START ---");
i2c_start();
i2c_send_byte({7'h50, 1'b0}, ack);
write_and_check(8'h11);
i2c_start();
i2c_send_byte({7'h2A, 1'b0}, ack);
check("address after repeated START ACKed", ack);
check("p_data_out == 54", p_data_out == 8'h54);
check("state DATA_RX", state_dbg == 4'd4);
i2c_stop();
#(4*Q);

$display("--- Test 4: address mismatch ---");
addr_match = 0;
i2c_start();
i2c_send_byte({7'h51, 1'b0}, ack);
check("no ACK on mismatch", !ack);
check("state IDLE", state_dbg == 4'd0);
check("busy low", !busy);
i2c_stop();
addr_match = 1;
#(4*Q);

$display("--- Test 5: STOP in the middle of a byte ---");
i2c_start();
i2c_send_byte({7'h50, 1'b0}, ack);
i2c_send_bits(8'hFF, 4);
i2c_stop();
check("STOP mid-byte -> IDLE", state_dbg == 4'd0);
#(4*Q);
i2c_start();
i2c_send_byte({7'h50, 1'b0}, ack);
check("clean address ACKed after aborted byte", ack);
check("address byte = A0", p_data_out == 8'hA0);
i2c_stop();
#(4*Q);

$display("--- Test 6: reset in the middle of a byte ---");
i2c_start();
i2c_send_byte({7'h50, 1'b0}, ack);
i2c_send_bits(8'hA5, 4);
do_reset();
check("reset mid-byte -> IDLE", state_dbg == 4'd0);
check("busy low", !busy);
i2c_start();
i2c_send_byte({7'h50, 1'b0}, ack);
check("address ACKed after reset", ack);
check("address byte = A0", p_data_out == 8'hA0);
i2c_stop();
#(4*Q);

$display("--- Test 7: SDA toggling while SCL is low ---");
i2c_start();
i2c_send_byte({7'h50, 1'b0}, ack);
sda_m_low = 1; #Q; sda_m_low = 0; #Q;
sda_m_low = 1; #Q; sda_m_low = 0; #Q;
check("no state change from SDA activity", state_dbg == 4'd4);
write_and_check(8'h5A);
i2c_stop();
#(4*Q);

$display("==== %0d passed, %0d failed ====", pass_cnt, fail_cnt);
$finish;
end

endmodule
