# Silicon Test Plan: OpenTarget-I3C (GF180MCU)

IEEE SSCS Chipathon 2026, Team A63 Technocrats.
Chip: MIPI I3C Target controller (SDR, up to 12.5 MHz SCL) with an SPI-to-APB3 bridge, GF180MCU 5.0 V, `spi_opentarget_i3c_top`.
Sign-off status (pre-silicon): DRC 0 errors, LVS match, 9-corner STA with 0 setup and 0 hold violations.
Items marked **(confirm)** are not in the files I have seen.

## 1. Goal

1. Does the chip power up and reset safely?
2. Does the SPI/APB register interface work (read/write, PID/BCR/DCR readback)?
3. Does it behave as a compliant I3C target on a real bus (DAA, CCCs, private R/W, IBI, Hot-Join, I2C coexistence)?
4. Over what supply, SCL frequency, core clock and temperature range does it work, and how much current does it draw?

Pass/fail is **behavioral match with the cocotb testbenches** (`cocotb/test_spi_opentarget_top.py`), which are the golden reference. Fmax, shmoo and current are characterization and are reported as measured.

## 2. Testbench

A host board acts as I3C Controller and SPI master, controlled from Python over USB. A bench supply powers the chip with a current limit. A logic analyzer and scope watch the bus.

| Block | Choice |
| --- | --- |
| DUT board | Socket or footprint for the delivered package, local VDD decoupling **(confirm package and pinout)** |
| I3C Controller | FPGA or MCU running an I3C controller (or bit-banged); drives `scl_pad_i` push-pull and shares `sda_pad`. Must be able to hold the bus idle for more than 200 us (Hot-Join test F9) |
| SDA pull-up | **External pull-up required**: the pad pull-ups are disabled (`sda_pad_PU = PD = 0`). Start with about 1 kohm to 2 kohm |
| SPI master + clocks | Same host board provides `spi_*`, `clk_i`, `host_clk_i` and `rst_ni`. See clock plan below |
| Level shifting | All pads are 5 V CMOS. A 3.3 V host may not reach VIH, so shift the inputs. SDA needs a fast, direction-aware shifter (push-pull phases), not a standard open-drain I2C shifter |
| Supply | Bench supply 4.5 V to 5.5 V, current limit, current readback |
| Instruments | Logic analyzer with I3C/I2C decode, 200 MHz scope, multimeter or shunt |
| Software | Python script replays test vectors, logs one CSV row per test (die ID, VDD, temp, SCL freq, clock freqs, SPI rate, test ID, result, current) |

### Clock plan (from RTL and tests)

| Clock | Role | Design value |
| --- | --- | --- |
| `clk_i` | Core / APB clock. RTL timers target this frequency | **50 MHz** |
| `host_clk_i` | Host-side FIFO interface, separate CDC-bridged domain; may be asynchronous to `clk_i` (or tied to it if synchronous) | 40 MHz or 50 MHz (both used in tests) |
| `spi_sclk_i` | SPI Mode 0, MSB first | 5 MHz (tests use 5 MHz with 50 MHz `clk_i`, so the bridge synchronizers can sample it). No guaranteed maximum in RTL |
| `scl_pad_i` | I3C SDR | up to 12.5 MHz |

Because RTL timers (200 us Hot-Join idle, glitch filter, bus timers) are sized for 50 MHz `clk_i`, **run all functional tests with `clk_i` at 50 MHz**. Lowering `clk_i` changes time-based behavior and is not a valid functional reference. "Slow" runs slow down only SCL and SPI.

### SPI frame (`spi_apb_bridge`)

Mode 0 (CPOL=0, CPHA=0), MSB first. Six bytes per transaction with `spi_cs_ni` low for the whole frame.

| Byte(s) | Meaning |
| --- | --- |
| 0 | Command: bit 7 = 1 write, 0 read |
| 1 | 8-bit APB address |
| 2 to 5 | 32-bit data, MSB first. Write: data out. Read: send four dummy bytes, response comes back on MISO |

### Register map (byte offsets, 4-byte aligned)

| Addr | Access | Meaning |
| --- | --- | --- |
| `0x00` | R/W | Core control |
| `0x04` | R/O | Core status |
| `0x08` | R/W | Static address: bit 31 enable, bits 6:0 address |
| `0x0C` | R/O | Dynamic address: bit 31 valid, bits 6:0 address |
| `0x10` | R/O | PID bits 31:0 |
| `0x14` | R/O | PID bits 47:32 |
| `0x18` | R/O | BCR bits 15:8, DCR bits 7:0 |
| `0x20` | W | TX FIFO: data in bits 7:0 |
| `0x24` | R | RX FIFO: bit 8 empty, bits 7:0 data. **A read pops the FIFO** |
| `0x28` | W | IBI control: bit 31 request, bit 30 PRN, bit 29 payload enable, bits 23:16 MDB, bits 15:0 payload |
| `0x2C` | W | Sideband config: bits 15:8 status, bits 7:0 MXDS |

Sources: `spi_apb_bridge.sv`, `i3c_apb_regs.sv`, `spi_opentarget_i3c_macro.sv`.

### Pins

| Pin | Dir | Pad type | Source / measurement |
| --- | --- | --- | --- |
| `rst_ni` | In | CMOS input, no pulls | Host GPIO (active low) |
| `clk_i` | In | CMOS input, no pulls | Function generator or FPGA PLL, 50 MHz |
| `host_clk_i` | In | CMOS input, no pulls | Same, 40 or 50 MHz (async to `clk_i` unless tied) |
| `spi_sclk_i`, `spi_cs_ni`, `spi_mosi_i` | In | CMOS input, no pulls | Host SPI master |
| `spi_miso_o` | Out | Bidirectional pad, output only, weakest drive | Host SPI MISO, scope |
| `scl_pad_i` | In | CMOS input, no pulls | I3C Controller (the chip never drives SCL) |
| `sda_pad` | Bidir | Input always on, core-controlled OE, weakest drive, no pulls | Shared with I3C Controller, external pull-up |
| `irq_o` | Out | Bidirectional pad, output only, weakest drive | Host GPIO / logic analyzer |
| `VDD`, `VSS` | Power | | Bench supply |

Because every output pad is set to the weakest drive (`PDRV = 00`), keep the load light (short traces, high-impedance probes) and check edge rates (T1 in section 4).

## 3. Test Sequence

Run on every die at 5.0 V, ambient, `clk_i` = 50 MHz. First at slow rates (1 MHz SCL, 1 MHz SPI), then at 12.5 MHz SCL and 5 MHz SPI.

**Order matters.** IBI and PRN need a dynamic address and IBIs enabled; Hot-Join needs *no* dynamic address. Run F9 before F3 (or after RSTDAA), and F7/F8 after F3 and F4.

| ID | Test | Stimulus | Pass criterion |
| --- | --- | --- | --- |
| B1 | Continuity | Resistance VDD to VSS, diode check on pins | No short, no open pin |
| B2 | Safe power-up | Current limit about 10 mA, clocks stopped, `rst_ni` low, ramp 0 to 5 V in 1 V steps | Static current in the microamp range |
| B3 | Reset and clocks | Release reset, start `clk_i` and `host_clk_i` at low frequency, then raise to 50 MHz | Current rises with frequency; `irq_o` and `spi_miso_o` settle to a known level |
| F1 | SPI register access | Write/read `0x00` and `0x08`; read `0x04`, `0x0C`, `0x10` to `0x18`; write to read-only addresses; walk address and data patterns | Matches register map; read-only registers reject writes. Write-only registers (`0x20`, `0x28`, `0x2C`) are checked through their bus-visible effect, not by readback. Do not poll `0x24` casually, a read pops the FIFO |
| F2 | Descriptor readback | Read `0x10`, `0x14`, `0x18` | PID = `{0x14[15:0], 0x10}`, BCR = `0x18[15:8]`, DCR = `0x18[7:0]`, all match RTL constants |
| F9 | Hot-Join | Dynamic address unassigned, HJ enabled, controller holds bus idle more than 200 us | Controller sees the HJ address; target then takes an address via ENTDAA (F3). **No SPI trigger exists**, so HJ is purely bus/idle driven. Check it does not fire with a DA assigned or before 200 us idle |
| F3 | Dynamic Address Assignment | ENTDAA from the I3C controller; read `0x0C` over SPI | Target accepts the address; PID/BCR/DCR returned correctly; `0x0C` bit 31 set and bits 6:0 equal the assigned address |
| F3b | Static address (optional) | Set `0x08` bit 31 and address, address target with it **(confirm intended use)** | Matches cocotb |
| F4 | Broadcast CCCs | ENEC, DISEC, RSTDAA, SETMWL | State/register effects match the testbench; RSTDAA clears `0x0C` valid |
| F5 | Direct CCCs | Write `0x2C` (status in 15:8, MXDS in 7:0), then GETPID, GETBCR, GETDCR, GETSTATUS, GETMXDS | Returned bytes match expected; GETSTATUS and GETMXDS return the values written to `0x2C` |
| F6 | Private write / read | Write: controller sends bytes, read `0x24` until bit 8 (empty) set. Read: load bytes via `0x20`, controller reads | Data bit-exact in both directions, correct order, empty flag correct, no lost or duplicated bytes |
| F7 | In-Band Interrupt | DA assigned, IBI enabled. Write `0x28` with bit 31 set, MDB in 23:16, optional payload (bit 29 plus 15:0). Controller ACKs | Controller sees correct address and MDB (and payload); request bit clears on completion; `irq_o` behaves as in RTL. Also test: IBI disabled via DISEC, or no DA, produces no IBI; controller NACK behavior matches cocotb |
| F8 | Pending Read Notification | Write `0x28` with bits 31 and 30 set | Controller sees PRN MDB `0xE0`, then reads data from TX FIFO. The pending flag is **sticky** and `host_prn_serviced_i` is tied low, so it cannot be cleared by the host. Run once per reset or power cycle and compare with the cocotb post-PRN state |
| F10 | I2C coexistence | Legacy I2C traffic to other addresses | Target stays silent, state unaffected |
| F11 | Illegal / error cases | Parity error, wrong address, HDR entry, reset mid-transfer | Matches the cocotb edge-case behavior; no hang that survives reset |
| F12 | Repeatability | Repeat F3 to F6 100 times, and after a power cycle | Identical results |

## 4. Characterization

| ID | Test | Method | Output |
| --- | --- | --- | --- |
| T1 | Pad drive and edges | Scope `sda_pad`, `spi_miso_o`, `irq_o` with realistic loading in push-pull and open-drain phases | Rise/fall times vs I3C SDR timing; load limit |
| P1 | SCL sweep | At 5.0 V, 50 MHz `clk_i`, run F3 and F6 at 1, 5, 10, 12.5, 15, 20 MHz | Highest passing SCL. Note 12.5 MHz SCL is only 4 `clk_i` cycles per period, so this is where core-clock margin shows first |
| P2 | Core clock sweep | Vary `clk_i` (for example 25, 40, 50, 60, 75 MHz) and `host_clk_i` (40, 50, plus asynchronous ratios such as 40 vs 50 MHz) around design values; keep SCL at 12.5 MHz | Highest passing frequency per clock; CDC works with `host_clk_i` asynchronous. Treat timer-based behavior changes at off-nominal `clk_i` as expected, not failures |
| P2b | SPI rate sweep | At 50 MHz `clk_i`, SPI at 1, 2, 5, 8, 10, 12.5 MHz | Highest passing SPI rate and the `clk_i`:SCLK ratio (design point is 10:1 at 5 MHz). No max is guaranteed in RTL, so report as measured |
| P3 | Voltage shmoo | VDD 4.50, 4.75, 5.00, 5.25, 5.50 V by the SCL/clock lists | Pass/fail map per die |
| P4 | Glitch filter | Inject spikes of 20, 40, 60, 100 ns on `scl_pad_i` and `sda_pad` | Spikes under the 50 ns spec rejected, longer ones pass through |
| P5 | Temperature | Repeat P3 near 0 C and 85 C if equipment allows | Fmax shift |
| W1 | Static current | Clocks stopped, reset asserted | Value recorded |
| W2 | Idle and active current | Idle bus vs continuous private transfers at low and design clock | Values recorded; compare with sign-off estimate as a ratio |

### Timing risk to watch

Sign-off hold slack is thin: the worst case is **+0.11 ns at the fast corner (-40 C, 5.5 V)**. Setup is comfortable (worst +2.9 ns at the slow corner), and one max-cap violation was reported at the slow corner (125 C, 4.5 V). A hold failure does not go away at a lower frequency, so run P3 at 5.5 V and low temperature early. A failure that disappears at a lower clock is setup; one that stays at 1 MHz and worsens at 5.5 V or in the cold is hold.

## 5. Pass / Fail

A die **passes** if B1 to B3 and F1 to F12 pass at 5.0 V with `clk_i` = 50 MHz, SPI at 5 MHz and SCL up to 12.5 MHz. T1, P1 to P5, W1 and W2 are reported as measured.

## 6. If a Test Fails

1. Rule out the board: swap the die, check level-shifter direction, SDA pull-up, supply ripple and clock edges at the pins.
2. Repeat at 1 MHz SCL and a slow SPI rate (keeping `clk_i` at 50 MHz) to separate timing from functional failures.
3. Narrow down using SPI-visible registers and FIFOs (`0x04` status, `0x0C` DA, `0x24` RX FIFO): PHY, FSM, CCC decoder, IBI/HJ controller, FIFO CDC or SPI/APB bridge. Failures only when `host_clk_i` is asynchronous point to the CDC.
4. Save the failing sequence and captures, then replay it in the cocotb and gate-level simulation.

## 7. Report

- Testbench details (board, instruments, level shifters, software).
- Per-die summary table, shmoo plot, current table, list of failing cases with diagnosis.
- Simulation vs measurement comparison, with deviations quantified.
- Vectors, scripts and raw logs published in the repository; a short guide on the open-source flow and pitfalls (5 V pads, I3C level shifting, weak pad drive) for future GF180 teams.
