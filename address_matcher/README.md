# I2C Address Matcher

A small combinational block that decides whether the address byte sent by an I2C master is addressed to this slave. Week 4 of `i2c-building-blocks`: it plugs into the slave FSM and shift register from the earlier weeks so the slave ACKs only when it is called.

Verified in two steps: a self-checking testbench on the matcher alone (26 checks), then a system testbench that drives the full slave from the bus side as a master would (13 checks).

## Architecture

![I2C Address Matcher Architecture](docs/slave_architecture.png)

## How it works

After a START, an I2C master sends one byte: a 7-bit address followed by a read/write bit. Every slave hears it. The one whose address matches must pull SDA low on the 9th clock (the ACK). Everyone else stays silent and ignores the transaction until the next START.

```
 START | A6 A5 A4 A3 A2 A1 A0 | R/W | ACK
        \_______ 7 bits ______/   1 = read, 0 = write
```

`i2c_addr_match` does exactly one comparison:

```
addr_match = (rx_byte[7:1] == own_addr)
```

The R/W bit (`rx_byte[0]`) is not part of the comparison. The FSM captures it separately to choose between the receive and transmit states.

| Port | Dir | Width | Description |
|---|---|---|---|
| `rx_byte` | in | 8 | Received byte, wired to `p_data_out` of the shift register |
| `own_addr` | in | 7 | This slave's address (usable range `0x08` to `0x77`) |
| `addr_match` | out | 1 | 1 when `rx_byte[7:1]` equals `own_addr` |

### Why it is combinational

The shift register is in its `DONE` state for exactly one clock cycle, and `p_data_out` holds the complete byte only during that cycle. The FSM looks at `addr_match` in that same cycle to decide between ACK and ignore. A registered matcher would deliver its answer one cycle too late, so every address would look like a mismatch. The output simply follows `rx_byte`, and the FSM only reads it when `byte_done` is high.

## Verification

### Unit testbench: `i2c_addr_match_tb.sv`

A directed, self-checking testbench. Comparisons use `===` so an X output counts as a failure.

| Test | What it checks |
|---|---|
| T1, T2 | Own address matches with write and with read |
| T3 to T9 | Each of the 7 address bits flipped, R/W = 0: no match |
| T10 | Same bit flips with R/W = 1: no match |
| T11, T12 | General call (`0x00`) and reserved `0x7F`: no match |
| T13, T14 | Extreme own addresses `0x08` and `0x77`, both R/W values |
| T15 | `own_addr` changes while `rx_byte` is held and the output follows |
| Extra | X on `rx_byte` gives an X output (no hidden latch) |

```
 [PASS] T1  own addr, write                rx_byte=01010100 own_addr=0101010 addr_match=1
 ...
 [PASS] EXTRA X on rx_byte gives X         rx_byte=xxxxxxxx own_addr=0101010 addr_match=x
 ======== SUMMARY ========
 PASS = 26 | FAIL = 0
 >>>> SIMULATION PASSED <<<<
```

### System testbench: `tb_i2c_slave_wp.sv`

The testbench acts as an I2C master (START, STOP, byte and ACK tasks) on an open-drain, pulled-up SDA bus and checks the ACK and the FSM state after each scenario. `own_addr` is `0x2A`.

| Test | Scenario | Expected |
|---|---|---|
| S1 | Matching write address | ACK, FSM in `DATA_RX` |
| S2 | Mismatching address | No ACK, FSM in `IDLE` |
| S3 | Match, then repeated START with a mismatching address | First ACKed, second not, FSM in `IDLE` |
| S4 | Mismatch, then repeated START with a matching address | First not ACKed, second ACKed |
| S5 | Matching read address | ACK, FSM in `DATA_TX` |
| S6 | STOP right after a matching address | FSM back in `IDLE` |

```
 [PASS] S1 matching write address is ACKed
 [PASS] S1 FSM reaches DATA_RX
 ...
 [PASS] S6 FSM returns to IDLE after STOP
 ======== SUMMARY ========
 PASS = 13 | FAIL = 0
 >>>> SIMULATION PASSED <<<<
```

### Waveform

![S1 waveform](docs/waveform.jpg)

S1 from START to STOP:
- **About 1 us:** START. `busy` rises and the FSM enters state 1 (`ADDR_RX`).
- **1 to 9 us:** eight SCL pulses shift the address into `p_data_out`, ending at `0x54`, which is `{7'h2A, 1'b0}`.
- **About 9 us:** `byte_done` pulses and `addr_match` goes high. The FSM moves to state 2 (`ADDR_ACK_SETUP`).
- **9.5 to 10.6 us:** `sda_pull_low` is high and SDA is held low. This is the ACK. States 3 (`ADDR_ACK_HOLD`) then 4 (`DATA_RX`).
- **About 11 us:** STOP, and the FSM returns to state 0.

`addr_match` is only meaningful in the `byte_done` cycle. The final `A8` on `p_data_out` is an extra SCL pulse before the STOP and is ignored.

## Scope and limitations

- 7-bit addressing only. General call (`0x00`) and 10-bit addresses are not matched.
- Verified through the address phase of the write path and the address ACK of a read. Data bytes after the address are not tested.
- The read data path is not implemented yet: `DATA_TX` does not drive data onto SDA.
- Directed tests only. No coverage is collected.

## File Hierarchy

| File | Role |
|---|---|
| `i2c_addr_match.sv` | RTL: combinational address matcher |
| `i2c_slave_wp_top.sv` | Top: matcher, slave FSM and shift register wired together |
| `i2c_slave_fsm.sv` | Slave-side protocol FSM (week 3) |
| `i2c_shift_register.sv` | Byte shift register (week 2) |
| `i2c_bus_pad.sv` | Open-drain bus pad (week 1) |
| `i2c_addr_match_tb.sv` | Unit testbench, 26 checks |
| `tb_i2c_slave_wp.sv` | System testbench, 13 checks |
| `i2c_addr_match_spec.md` | Block specification |
| `tb_i2c_slave_wp_test_spec.md` | System test specification |

## Compilation & Simulation

```bash
python run.py
```

Executes the entire Questa workflow and logs the simulation result into `simulation_history.log`.