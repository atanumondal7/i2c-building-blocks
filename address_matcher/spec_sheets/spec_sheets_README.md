# Spec Sheets

Specification documents for the I2C address matcher block.

| File | Describes |
|---|---|
| [`i2c_addr_match_spec.pdf`](i2c_addr_match_spec.pdf) | The `i2c_addr_match` block: ports, matching rule, timing, integration with the slave FSM, and unit test plan |
| [`tb_i2c_slave_wp_test_spec.pdf`](tb_i2c_slave_wp_test_spec.pdf) | The system testbench `tb_i2c_slave_wp`: environment, bit timing, and the six test scenarios S1 to S6 |

## Where these came from

These spec sheets were generated with AI (Claude, by Anthropic). I did not get them from an external source: they are not a vendor datasheet, a company document or a published standard.

They were written from the RTL and testbenches in this repository plus general knowledge of the I2C protocol. The I2C reserved-address table follows the NXP I2C-bus specification (UM10204), and that document is the authoritative reference if anything here disagrees with it.

Treat them as design and verification notes that describe this project, not as an official specification. They may contain mistakes.
