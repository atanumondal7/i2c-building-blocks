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
output logic sda_sampled,
output logic [3:0] state_dbg
);

typedef enum logic [3:0] {
IDLE = 4'd0,
ADDR_RX = 4'd1,
ADDR_ACK_SETUP = 4'd2,
ADDR_ACK_HOLD = 4'd3,
DATA_RX = 4'd4,
RX_ACK_SETUP = 4'd5,
RX_ACK_HOLD = 4'd6,
DATA_TX = 4'd7,
TX_ACK = 4'd8
} state_t;

state_t current_state, next_state;

logic scl_sync0;
logic scl_sync1;
logic scl_prev;

logic sda_sync0;
logic sda_sync1;
logic sda_prev;

logic scl_rise;
logic scl_fall;
logic sda_rise;
logic sda_fall;

logic start_det;
logic stop_det;

logic rw;
logic master_nack;

always_ff @(posedge clk or negedge rst_n) begin

if(!rst_n) begin
scl_sync0 <= '1;
scl_sync1 <= '1;
end

else begin
scl_sync0 <= scl_in;
scl_sync1 <= scl_sync0;
end

end

always_ff @(posedge clk or negedge rst_n) begin

if(!rst_n) begin
sda_sync0 <= '1;
sda_sync1 <= '1;
end

else begin
sda_sync0 <= sda_in;
sda_sync1 <= sda_sync0;
end

end

always_ff @(posedge clk or negedge rst_n) begin

if(!rst_n) begin
scl_prev <= '1;
sda_prev <= '1;
end

else begin
scl_prev <= scl_sync1;
sda_prev <= sda_sync1;
end

end

assign scl_rise = scl_sync1 & ~scl_prev;
assign scl_fall = ~scl_sync1 & scl_prev;

assign sda_rise = sda_sync1 & ~sda_prev;
assign sda_fall = ~sda_sync1 & sda_prev;

assign start_det = (sda_fall && scl_sync1);
assign stop_det = (sda_rise && scl_sync1);

assign sda_sampled = sda_sync1;

always_ff @(posedge clk or negedge rst_n) begin

if(!rst_n) begin
current_state <= IDLE;
end

else begin
current_state <= next_state;
end

end

always_comb begin

next_state = current_state;

if(stop_det) begin
next_state = IDLE;
end
else if(start_det) begin
next_state = ADDR_RX;
end
else begin
case(current_state) 

ADDR_RX: begin

if(byte_done && addr_match) begin
next_state = ADDR_ACK_SETUP;
end

else if(byte_done && !addr_match) begin
next_state = IDLE;
end

end

ADDR_ACK_SETUP: begin

if(scl_fall) begin
next_state = ADDR_ACK_HOLD;
end

end

ADDR_ACK_HOLD: begin

if(scl_fall) begin

if(rw) begin
next_state = DATA_TX;
end

else begin
next_state = DATA_RX;
end

end

end

DATA_RX: begin

if(byte_done) begin
next_state = RX_ACK_SETUP;
end

end

RX_ACK_SETUP: begin

if(scl_fall) begin
next_state = RX_ACK_HOLD;
end

end

RX_ACK_HOLD: begin

if(scl_fall) begin
next_state = DATA_RX;
end

end

DATA_TX: begin

if(byte_done) begin
next_state = TX_ACK;
end

end

TX_ACK: begin

if(scl_fall && !master_nack) begin
next_state = DATA_TX;
end

else if(scl_fall && master_nack) begin
next_state = IDLE;
end

end

default: next_state = IDLE;

endcase

end

end

assign state_dbg = current_state;

always_comb begin

sda_pull_low = 1'b0;
sh_load      = 1'b0;
sh_shift_en  = 1'b0;
sh_direction = 1'b0;
busy = (current_state != IDLE);

sh_load = start_det | stop_det;

case (current_state)

ADDR_RX, DATA_RX: begin
sh_shift_en = scl_rise;
end

ADDR_ACK_HOLD, RX_ACK_HOLD: begin
sda_pull_low = 1'b1;
end

default: ;

endcase

end

always_ff @(posedge clk or negedge rst_n) begin
if (!rst_n)
rw <= 1'b0;
else if (current_state == ADDR_RX && byte_done)
rw <= p_data_out[0];
end

endmodule