module i2c_addr_match (
input logic [7:0] rx_byte,    
input logic [6:0] own_addr,
output logic addr_match
);

assign addr_match = (rx_byte[7:1] == own_addr);

endmodule