`timescale 1ns/1ps

module tb_i2c_slave_wp;

localparam logic [3:0] S_IDLE    = 4'd0;
localparam logic [3:0] S_ADDR_RX = 4'd1;
localparam logic [3:0] S_DATA_RX = 4'd4;
localparam logic [3:0] S_DATA_TX = 4'd7;

logic clk = 0;
logic rst_n;
logic scl = 1'b1;
tri1  sda;
logic [7:0] p_data_out;
logic busy;
logic [3:0] state_dbg;

logic [6:0] own_addr = 7'h2A;
logic master_sda_low = 1'b0;

int pass_cnt = 0;
int fail_cnt = 0;

assign sda = master_sda_low ? 1'b0 : 1'bz;

always #5 clk = ~clk;

i2c_slave_wp_top u_top (
.clk        (clk),
.rst_n      (rst_n),
.scl        (scl),
.sda        (sda),
.own_addr   (own_addr),
.p_data_out (p_data_out),
.busy       (busy),
.state_dbg  (state_dbg)
);

task automatic check(input bit cond, input string name);
if (cond) begin
pass_cnt++;
$display("[PASS] %s", name);
end
else begin
fail_cnt++;
$error("[FAIL] %s (state_dbg=%0d)", name, state_dbg);
end
endtask

task automatic i2c_start;
master_sda_low = 1'b0;  #250;
scl = 1'b1;             #500;
master_sda_low = 1'b1;  #500;
scl = 1'b0;             #250;
endtask

task automatic i2c_stop;
master_sda_low = 1'b1;  #250;
scl = 1'b1;             #500;
master_sda_low = 1'b0;  #500;
endtask

task automatic send_bit(input bit b);
master_sda_low = !b;    #250;
scl = 1'b1;             #500;
scl = 1'b0;             #250;
endtask

task automatic get_ack(output bit ack);
master_sda_low = 1'b0;  #250;
scl = 1'b1;             #250;
ack = (sda === 1'b0);
#250;
scl = 1'b0;             #250;
endtask

task automatic send_byte(input logic [7:0] data, output bit ack);
for (int i = 7; i >= 0; i--) send_bit(data[i]);
get_ack(ack);
endtask

bit ack;

initial begin

rst_n = 1'b0;
#100;
rst_n = 1'b1;
#200;

i2c_start();
send_byte({own_addr, 1'b0}, ack);
check(ack === 1'b1,            "S1 matching write address is ACKed");
check(state_dbg === S_DATA_RX, "S1 FSM reaches DATA_RX");
i2c_stop();
#1000;

i2c_start();
send_byte({7'h2B, 1'b0}, ack);
check(ack === 1'b0,            "S2 mismatching address is NOT ACKed");
check(state_dbg === S_IDLE,    "S2 FSM goes to IDLE");
i2c_stop();
#1000;

i2c_start();
send_byte({own_addr, 1'b0}, ack);
check(ack === 1'b1,            "S3 first address ACKed");
i2c_start();
send_byte({7'h2B, 1'b0}, ack);
check(ack === 1'b0,            "S3 second (mismatching) address NOT ACKed");
check(state_dbg === S_IDLE,    "S3 FSM ends in IDLE");
i2c_stop();
#1000;

i2c_start();
send_byte({7'h2B, 1'b0}, ack);
check(ack === 1'b0,            "S4 first (mismatching) address NOT ACKed");
i2c_start();
send_byte({own_addr, 1'b0}, ack);
check(ack === 1'b1,            "S4 second (matching) address ACKed");
i2c_stop();
#1000;

i2c_start();
send_byte({own_addr, 1'b1}, ack);
check(ack === 1'b1,            "S5 matching read address ACKed");
check(state_dbg === S_DATA_TX, "S5 FSM reaches DATA_TX");
i2c_stop();
#1000;

i2c_start();
send_byte({own_addr, 1'b0}, ack);
check(ack === 1'b1,            "S6 matching address ACKed before STOP");
i2c_stop();
#200;
check(state_dbg === S_IDLE,    "S6 FSM returns to IDLE after STOP");
#1000;

$display("======== SUMMARY ========");
$display("PASS = %0d | FAIL = %0d", pass_cnt, fail_cnt);
if (fail_cnt == 0) $display(">>>> SIMULATION PASSED <<<<");
else               $display(">>>> SIMULATION FAILED <<<<");
$finish;

end

initial begin
#500_000;
$fatal(1, "Watchdog timeout");
end

endmodule
