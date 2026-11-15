module i2c_slave_fsm (
input logic clk,
input logic rst_n,
input logic scl_in,
input logic sda_in,
input logic byte_done,
input logic [7:0] p_data_out,
input logic addr_match,
output logic sda_pull_low,
output logic sh_load,
output logic sh_direction,
output logic sh_shift_en,
output logic busy,
output logic [3:0] state_dbg
);

logic sync0;
logic sync1;

always @(posedge clk or negedge rst_n) begin

if(!rst_n) begin
sync0 <= '0;
sync1 <= '0;
end

else begin
sync0 <= scl_in;
sync1 <= sync0;
end

end