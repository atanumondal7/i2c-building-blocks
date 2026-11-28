`timescale 1ns/1ps
module tb_i2c_slave_wp;

logic       clk = 0, rst_n = 0;
logic       scl = 1;
logic       sda_m_low = 0;
tri1        sda;
logic [7:0] p_data_out;
logic       busy;
logic [3:0] state_dbg;

assign sda = sda_m_low ? 1'b0 : 1'bz;

always #5 clk = ~clk;

i2c_slave_wp_top dut (
.clk(clk), .rst_n(rst_n), .scl(scl), .sda(sda),
.p_data_out(p_data_out), .busy(busy), .state_dbg(state_dbg)
);

localparam Q = 250;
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

logic ack;

initial begin
repeat (5) @(posedge clk);
rst_n = 1;
repeat (5) @(posedge clk);

i2c_start();
i2c_send_byte({7'h50, 1'b0}, ack);

if (ack)                    $display("PASS: address ACKed");
else                        $display("FAIL: no ACK");
if (state_dbg == 4'd4)      $display("PASS: reached DATA_RX");
else                        $display("FAIL: state = %0d", state_dbg);
if (p_data_out == 8'hA0)    $display("PASS: address byte = A0");
else                        $display("FAIL: p_data_out = %h", p_data_out);

i2c_stop();
#1000; 

$finish;
end

initial begin
$dumpfile("wp.vcd");
$dumpvars(0, tb_i2c_slave_wp);
end

endmodule