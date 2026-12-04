# Week 3: I2C Slave Protocol FSM (`i2c_slave_fsm`)

## Overview

Week 1 gave the design an open-drain pad, and week 2 gave it a shift register that turns bytes into bits and back. What was still missing is anything that knows *when* a byte starts, whose turn it is on SDA, and when to acknowledge. That is the job of this module.

`i2c_slave_fsm` is the slave-side protocol controller. It watches SCL and SDA, detects START and STOP conditions, tells the shift register when to shift, and pulls SDA low for the ACK bit. It runs entirely on the system clock: SCL and SDA are treated as ordinary data and brought into the clock domain through synchronizers, never used as clocks.

This week covers the **write path** (master writes to slave): address phase, ACK, and any number of data bytes, each ACKed, until STOP. The read-path states exist in the state list but are not implemented yet (see [Limitations](#limitations-and-next-steps)). Address comparison is stubbed with an `addr_match` input until week 4.

## Block Diagrams

### State Diagram

![State diagram](docs/state_diagram.png)

### Waveform

![Waveform of an address write and ACK](docs/waveform.png)

### What a Write Looks Like on the Bus

```text
          START      bit7  bit6  ...  bit0     ACK
SCL   ‾‾‾‾‾‾‾\___/‾‾\__/‾‾\__ ... /‾‾\__/‾‾\__/‾‾‾‾
SDA   ‾‾‾‾‾\_______X=====X=====  ...  X=====\_________
          ^                                    ^
     SDA falls while                      slave pulls SDA low
     SCL is high                          (this is the ACK)
```

## Ports

| Port | Dir | Width | Description |
| :--- | :---: | :---: | :--- |
| `clk` | in | 1 | System clock. Everything is synchronous to the rising edge. |
| `rst_n` | in | 1 | Active-low asynchronous reset. Returns the FSM to `IDLE`. |
| `scl_in` | in | 1 | Raw SCL from the bus. Synchronized internally. |
| `sda_in` | in | 1 | Raw SDA from the bus. Synchronized internally. |
| `byte_done` | in | 1 | From the shift register: a full byte of 8 shifts has completed. |
| `p_data_out` | in | 8 | From the shift register. Bit 0 is the R/W bit during the address phase. |
| `addr_match` | in | 1 | Address matcher result. Tied high until week 4. |
| `sda_pull_low` | out | 1 | `1` pulls SDA low (to the open-drain pad). The FSM never drives SDA high. |
| `sh_load` | out | 1 | Load/clear request to the shift register. Pulses on START and STOP. |
| `sh_shift_en` | out | 1 | Shift request to the shift register. |
| `sh_direction` | out | 1 | Shift direction. `0` = shift left, MSB first (the I2C order). |
| `busy` | out | 1 | High whenever the FSM is not in `IDLE`. |
| `sda_sampled` | out | 1 | Synchronized SDA, wired to the shift register's `s_data_in`. |
| `state_dbg` | out | 4 | Current state, for waveform debugging. |

## Behavior

### Bus Front End

| Signal | Definition |
| :--- | :--- |
| `scl_sync1`, `sda_sync1` | Raw inputs through two flip-flops (metastability protection). |
| `scl_prev`, `sda_prev` | One more flip-flop each, holding the previous synchronized value. |
| `scl_rise` / `scl_fall` | One-cycle pulses: `sync1 & ~prev` and `~sync1 & prev`. |
| `sda_rise` / `sda_fall` | Same, for SDA. |
| `start_det` | `sda_fall && scl_sync1` (SDA falls while SCL is high). |
| `stop_det` | `sda_rise && scl_sync1` (SDA rises while SCL is high). |

All synchronizer and previous-value flops reset to `1`, because both lines idle high.

### FSM States

| State | Code | What the FSM is doing |
| :--- | :---: | :--- |
| `IDLE` | 0 | Bus free. SDA released. Waiting for START. |
| `ADDR_RX` | 1 | Shifting in the 8-bit address + R/W byte. |
| `ADDR_ACK_SETUP` | 2 | Byte finished, but SCL is still high. Wait for it to fall. |
| `ADDR_ACK_HOLD` | 3 | SDA pulled low for the 9th clock pulse (the ACK). |
| `DATA_RX` | 4 | Shifting in a data byte (master write). |
| `RX_ACK_SETUP` | 5 | Same wait as `ADDR_ACK_SETUP`, after a data byte. |
| `RX_ACK_HOLD` | 6 | SDA pulled low for the data ACK. |
| `DATA_TX` | 7 | Reserved for the read path. |
| `TX_ACK` | 8 | Reserved for the read path. |

### Transitions

Two events override the state-specific rules and are checked first, in this order:

| Priority | Condition | Next state |
| :---: | :--- | :---: |
| 1 | `stop_det` | `IDLE` |
| 2 | `start_det` (including a repeated START) | `ADDR_RX` |

Otherwise:

| State | Condition | Next state |
| :---: | :--- | :---: |
| `ADDR_RX` | `byte_done` and `addr_match` | `ADDR_ACK_SETUP` |
| `ADDR_RX` | `byte_done` and not `addr_match` | `IDLE` |
| `ADDR_ACK_SETUP` | `scl_fall` | `ADDR_ACK_HOLD` |
| `ADDR_ACK_HOLD` | `scl_fall` and R/W = 0 | `DATA_RX` |
| `ADDR_ACK_HOLD` | `scl_fall` and R/W = 1 | `DATA_TX` |
| `DATA_RX` | `byte_done` | `RX_ACK_SETUP` |
| `RX_ACK_SETUP` | `scl_fall` | `RX_ACK_HOLD` |
| `RX_ACK_HOLD` | `scl_fall` | `DATA_RX` |
| `DATA_TX`, `TX_ACK` | (read path, not implemented) | |
| any other / unused code | | `IDLE` |

### Outputs

| Output | Value |
| :--- | :--- |
| `sh_shift_en` | `scl_rise` while in `ADDR_RX` or `DATA_RX`, otherwise `0`. |
| `sda_pull_low` | `1` in `ADDR_ACK_HOLD` and `RX_ACK_HOLD`, otherwise `0`. |
| `sh_load` | `start_det \| stop_det`. |
| `sh_direction` | `0` (shift left, MSB first). |
| `busy` | `current_state != IDLE`. |

The R/W bit is captured into a small register (`rw`) from `p_data_out[0]` on the cycle `byte_done` arrives in `ADDR_RX`, because the shift register's contents change again as soon as the next byte starts.

## Notes on the Design

- **SCL is data, not a clock.** The state register runs on `clk`. Bus events are one-cycle pulses in that domain, so there is a single clock domain and the synchronizers are the only crossing. The clock has to be comfortably faster than SCL (a rule of thumb is 4x to 8x or more; the testbench uses 100x).
- **SDA only changes while SCL is low** (except for START and STOP). The FSM samples received bits on `scl_rise`, which is the middle of the stable window.
- **The ACK is two states, not one.** See bug 1 below.
- **The FSM never drives SDA high.** It either pulls the line low or releases it. The pull-up (or the week 1 pad's open-drain behavior) does the rest.
- **Wrapper.** `i2c_slave_wp_top` connects the FSM to the week 2 shift register (`sda_sampled` feeds `s_data_in`) and models the open-drain line with a tri-state assign. `addr_match` is a port on the wrapper so the testbench can force a mismatch. The week 1 pad is not in the loop yet.
- **Mismatched address.** The FSM returns to `IDLE` without ACKing and ignores everything until the next START.

## Bugs Along the Way

Some of these were caught on paper, some in simulation. Each one changed the design.

### 1. The ACK that would have looked like a START

The first state list had a single ACK state per phase. It looked fine until the timing was worked through: `byte_done` fires right after the 8th `scl_rise`, while SCL is still high. Pulling SDA low at that moment is a falling SDA with SCL high, which is exactly a START condition. The master (and any other device on the bus) would read the ACK as a new transaction.

The fix is to wait. Each ACK became two states: a `SETUP` state that waits for SCL to fall, and a `HOLD` state that pulls SDA low for the 9th pulse. That took the design from 7 states to 9 (counting the two reserved read-path states).

### 2. Resetting the synchronizers to 0

The synchronizers were first written to reset to `0`. But both lines idle high, so right after reset the first real sample shifts a `1` in behind the `0`, and the edge detector reports a rising edge that never happened. Depending on the other line, that can turn into a false STOP straight out of reset. All synchronizer and previous-value flops now reset to `1`.

### 3. A STOP nobody was listening for

The first draft of the next-state logic only looked for START in `IDLE` and never looked for STOP at all. A STOP in the middle of a transfer would have left the FSM stuck waiting for bits that were never coming. START and STOP now sit in front of the `case` statement as a priority check, so they win in every state. This is also what makes repeated START work for free.

### 4. The first bit that vanished

This was the big one, and it was not in the FSM.

The first simulation of the address write failed three ways at once:

| Check | Result |
| :--- | :--- |
| Address ACKed | `FAIL: no ACK` |
| State after the byte | `FAIL: state = 3` (expected 4) |
| `p_data_out` | `FAIL: p_data_out = 41` (expected `A0`) |

The `0x41` was the clue. The master sent `1010_0000`. What came back was `0100_0001`. That is the original byte with its first bit missing, shifted along, and a `1` at the end: the released SDA from the ACK slot, shifted in as a ninth bit. So the register was taking **nine** shift pulses to finish a byte, which also explains the other two failures. `byte_done` arrived one pulse late, so the FSM reached the ACK states a pulse late, and `sda_pull_low` never rose during the 9th clock.

The cause was in the week 2 shift register. From `IDLE`, a `shift_en` moved the FSM to `SHIFT`, but the datapath only shifted when the *current* state was `SHIFT`. So the first `shift_en` of every byte changed the state and shifted nothing. The fix was an `IDLE` case in the datapath that performs the shift (and sets `bit_cnt` to 1) when `shift_en` arrives. This is patched in the week 2 module as well.

The lesson here was a good one. The shift register had been finished and tested on its own, and the bug slipped through. It took a real bus-style sequence, with the FSM and an independent master model on either side, to expose it.

### 5. Half-finished bytes

A START or STOP in the middle of a byte (an aborted transfer, or a repeated START) leaves the shift register with a partial bit count. The next address byte would then start misaligned and finish early. This one was spotted in review before it ever failed: `sh_load` is pulsed on every `start_det` and `stop_det`, which makes the shift register throw away whatever it was holding. Tests 3, 5 and 6 below exist specifically to check it.

### Smaller ones

- A `default: next_state = IDLE;` line got pasted into the output logic block, which would have driven `next_state` from two `always_comb` blocks.
- A missing `endmodule` on the FSM produced a confusing `timescale` warning and an "unexpected end of source" error that pointed at the testbench, not at the FSM.
- The testbench used `addr_match` on the DUT instance without declaring it.

## Verification

`tb_i2c_slave_wp.sv` is a self-checking, directed testbench. It plays the role of an I2C master against the FSM and shift register through `i2c_slave_wp_top`.

- **The bus** is a `tri1` net, which acts as the pull-up resistor. The master and the DUT can each only pull SDA low or let go, the same as real open-drain.
- **Timing:** `clk` is 100 MHz and SCL is 1 µs, so the FSM has about 100 clock cycles per SCL period.
- **Tasks:** `i2c_start`, `i2c_send_byte` (returns the sampled ACK), `i2c_send_bits` (partial byte), `i2c_stop`, plus `check`, `do_reset` and `write_and_check` helpers.

| # | Test | What it proves |
| :---: | :--- | :--- |
| 1 | Address write `0x50`, W | ACK on the 9th pulse, state reaches `DATA_RX`, `p_data_out == A0`, `busy` high |
| 2 | Three data bytes (`A5`, `3C`, `FF`), then STOP | Receive/ACK loop repeats correctly; STOP returns to `IDLE`, `busy` low |
| 3 | Repeated START with a new address | START restarts byte alignment; new address is ACKed and read as `0x54` |
| 4 | `addr_match = 0` | No ACK, FSM returns to `IDLE` |
| 5 | STOP after only 4 bits, then a clean transaction | Aborted byte does not corrupt the next transaction |
| 6 | Reset after 4 bits, then a clean transaction | Reset recovers from mid-byte; no false START after reset |
| 7 | SDA toggled while SCL is low | No state change; the next byte is still aligned |

## Simulation Results

```text
# --- Test 1: address write ---
# PASS: address ACKed
# PASS: state DATA_RX
# PASS: address byte = A0
# PASS: busy high
# --- Test 2: multi-byte write, then STOP ---
# PASS: byte a5 ACKed
# PASS: p_data_out == a5
# ...
# --- Test 7: SDA toggling while SCL is low ---
# PASS: no state change from SDA activity
# PASS: byte 5a ACKed
# PASS: p_data_out == 5a
# PASS: state DATA_RX
# ==== 35 passed, 0 failed ====
```

## Limitations and Next Steps

- **Read path.** `DATA_TX` and `TX_ACK` are placeholders. Transmitting needs the shift register's `s_data_out` wired to `sda_pull_low`, a way to load the byte to send, and the master ACK/NACK sampled on the 9th pulse.
- **Address matching** is a single `addr_match` input, tied high. Week 4 replaces the stub.
- **Not covered:** clock stretching, 10-bit addressing, multi-master arbitration.
- **The week 1 open-drain pad** is modeled by a tri-state assign in the wrapper and has not been dropped into the loop yet.

## Files

| File | Description |
| :--- | :--- |
| [`i2c_slave_fsm.sv`](rtl/i2c_slave_fsm.sv) | The slave protocol FSM |
| [`i2c_slave_wp_top.sv`](rtl/i2c_slave_wp_top.sv) | Wrapper: FSM + shift register + open-drain line model |
| [`tb_i2c_slave_wp.sv`](testbench/tb_i2c_slave_wp.sv) | Self-checking directed testbench with an I2C master model |
| [`i2c_shift_register.sv`](../week2_shift_register/rtl/i2c_shift_register.sv) | Week 2 shift register (with the first-bit fix from bug 4) |