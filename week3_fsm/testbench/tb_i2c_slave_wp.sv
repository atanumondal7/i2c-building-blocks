module tb_i2c_slave_wp.sv;

logic clk;
logic rst_n;
logic scl;
logic sda;
logic [7:0] p_data_out;
logic busy;
logic [3:0] state_dbg;