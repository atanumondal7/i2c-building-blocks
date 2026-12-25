module i2c_slave_wp_top (
input logic clk,
input logic rst_n,
input logic scl,
inout tri sda,
input logic [6:0] own_addr,
output logic [7:0] p_data_out,
output logic busy,
output logic [3:0] state_dbg
);

logic sda_pull_low, sda_sampled;
logic sh_load, sh_shift_en, sh_direction;
logic byte_done;

logic addr_match;

assign sda = sda_pull_low ? 1'b0 : 1'bz;

i2c_addr_match u_match (
.rx_byte(p_data_out),
.own_addr(own_addr),
.addr_match(addr_match)
);

i2c_slave_fsm u_fsm (
.clk(clk),
.rst_n(rst_n),
.scl_in(scl),
.sda_in(sda),
.byte_done(byte_done),
.p_data_out(p_data_out),
.addr_match(addr_match),
.sda_pull_low(sda_pull_low),
.sda_sampled(sda_sampled),
.sh_load(sh_load),
.sh_shift_en(sh_shift_en),
.sh_direction(sh_direction),
.busy(busy),
.state_dbg(state_dbg)
);

i2c_shift_register u_sr (
.clk(clk),
.rst_n(rst_n),
.load(sh_load),
.shift_en(sh_shift_en),
.direction(sh_direction),
.p_data_in(8'h00),
.s_data_in(sda_sampled),
.p_data_out(p_data_out),
.s_data_out(),
.byte_done(byte_done)
);

endmodule