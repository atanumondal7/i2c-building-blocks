# I2C Protocol

An I2C slave built from the ground up in SystemVerilog, one block at a time. Each block gets its own design, its own self-checking testbench and its own write-up before the next one starts. Once the pieces are in place they are wired into a single slave, and the whole design is verified with a UVM testbench.

The repo is a work in progress, and it is meant to be read that way. Every finished block is documented in full, including the bugs found along the way, and the rest of the plan is laid out below.

## Status at a Glance

| Block | What it does | Status |
| :--- | :--- | :---: |
| [Open-drain bus pad](week1_open_drain_pad) | Pulls SDA low or releases it, the way an I2C line works | Done |
| [Shift register](week2_shift_register) | Converts between bytes and bits, and flags a finished byte | Done |
| [Slave protocol FSM](week3_fsm) | START/STOP detection, address and data reception, ACK generation (write path) | Done |
| [Address matcher](week4_address_matcher) | Decides whether a received address belongs to this slave | In progress |
| Top level | Pad, shift register, FSM and matcher wired into one slave | Planned |
| Read path | Transmits bytes to the master and handles its ACK/NACK | Planned |
| UVM testbench | Verification environment for the integrated design | Planned |

## How I2C works

I2C connects devices with two wires: a clock (SCL) and a data line (SDA). Both are open-drain: a device can only pull a line low or let go, and a pull-up resistor brings it high. That is what allows several devices to share one wire safely.

- A **master** generates SCL and starts every transaction. A **slave** responds.
- A transaction begins with a **START** (SDA falls while SCL is high) and ends with a **STOP** (SDA rises while SCL is high).
- The first byte is a **7-bit address plus a read/write bit**. Every byte is sent MSB first, and the receiver pulls SDA low on a ninth clock pulse to **acknowledge** it.
- SDA changes only while SCL is low and is sampled while SCL is high. START and STOP are the only exceptions.

This project builds the slave side.

## Architecture

```text
                 SCL / SDA
                     |
             +-------+--------+
             |  open-drain    |
             |  bus pad       |
             +-------+--------+
                     |
             +-------+--------+        +------------------+
             |  slave FSM     |<------>|  shift register  |
             |  (protocol)    |        +------------------+
             +-------+--------+
                     |
             +-------+--------+
             | address matcher|
             +----------------+
```

A write transaction flows through the blocks like this:

1. The **bus pad** puts the slave on the shared SDA line, pulling it low only when the design wants to send a 0 or an ACK.
2. The **slave FSM** watches SCL and SDA through synchronizers, detects START and STOP, and keeps track of where the transaction is: address phase, ACK, data phase, ACK again.
3. On every rising edge of SCL it tells the **shift register** to shift one more bit in. After eight, the shift register raises `byte_done`.
4. The first byte is the address. The **address matcher** checks it against the slave's own address, and the FSM only acknowledges if it matches.
5. Each data byte after that is shifted in and acknowledged the same way, until the master sends STOP.

The FSM runs on the system clock and treats SCL and SDA as data, never as clocks.

## Blocks

### Open-drain bus pad (done)
The interface between the design and the bus. It can drive SDA low or release it, and never drives it high, so the pull-up and the other devices on the bus stay in charge of the high level.

### Shift register (done)
An 8-bit register that loads a parallel byte or shifts bits in and out one at a time, in either direction. A small FSM counts eight shifts and raises `byte_done` for one cycle. Its testbench uses a cycle-accurate reference model with directed and random stimulus.

### Slave protocol FSM (done, write path)
Nine states, seven in use (the other two are reserved for the read path). It covers START and STOP detection, address reception, ACK generation and multi-byte writes, with START and STOP handled in every state so a transfer can be aborted or restarted at any point. A directed testbench with an I2C master model runs seven tests and 35 checks, covering multi-byte writes, repeated START, address mismatch, and STOP or reset in the middle of a byte.

### Address matcher (in progress)
Today the FSM takes a match signal that is tied high, so it acknowledges every address. The matcher replaces that stub: it compares the 7 received address bits with the slave's own address, so the slave only responds when it is actually being called.

### Top level (planned)
One module that connects the pad, shift register, FSM and matcher. Until then, the FSM and shift register are tested together in a small wrapper that models the open-drain line with a tri-state assign. Bringing in the real pad is part of this step.

### Read path (planned)
The remaining half of the protocol: sending bytes to the master. The shift register's serial output has to drive SDA, the byte to send has to be loaded, and the master's ACK or NACK on the ninth pulse decides whether the transfer continues.

### UVM testbench (planned)
A verification environment for the integrated slave, with an I2C master driver, a monitor, a scoreboard and functional coverage, built on top of the directed tests that already exist for the individual blocks.

## How the Blocks Are Built

1. Write down the interface and behavior in the block's README.
2. Build the RTL and a self-checking testbench.
3. Integrate it with the blocks before it, and test the combination.

The third step earns its place. The shift register passed its own testbench in week 2. The bug in it, which dropped the first bit of every byte, only showed up once the slave FSM was driving it from a bus-style master. That story is in the [slave FSM README](week3_fsm).

## Repository Layout

```text
i2c-building-blocks/
  week1_open_drain_pad/
  week2_shift_register/
  week3_fsm/
  week4_address_matcher/
```

Each folder has its own README with the ports, behavior, diagrams and simulation results.

## Tools

SystemVerilog, simulated in ModelSim/Questa.