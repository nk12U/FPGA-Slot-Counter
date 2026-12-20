# FPGA Slot Counter

A 4-digit counter and slot machine for the BASYS3 7-segment display, written in Verilog.

## How to use

| Input | Board | Function |
|---|---|---|
| `RESET` | SW0 | Reset |
| `BTNC` | Center | Start / confirm / stop |
| `BTNL` / `BTNR` | Left / Right | Select a digit |
| `BTNU` / `BTND` | Up / Down | Change a digit / spin speed |
| `SW1`–`SW4` | SW15–SW12 | `GRAY` / `JOHNSON` / `DOWNCOUNT` / `SLOT` while on (SW1 first) |

| Mode | Behavior |
|---|---|
| `SET3`–`SET0` | Set the start value; the selected digit stays lit |
| `COUNT` / `DOWNCOUNT` | Decimal up / down counter, every 0.5 s |
| `GRAY` / `JOHNSON` | 4-bit Gray / Johnson counter, one bit per digit, every 0.5 s |
| `SLOT` | `BTNC` stops the digits left to right (four of a kind wins), then starts the next game. Speed: 0.5 / 0.25 / 0.125 / 0.0625 s |

## State Transition Diagram

<img src="image/state%20transition%20diagram.png">

## I/O interface (`CONTROL`)

| Port | Width | Description |
|---|---|---|
| `I_RESET` / `I_CLK` | 1 | Reset / 390.625 kHz clock |
| `I_BTNU` `I_BTNL` `I_BTNC` `I_BTNR` `I_BTND` | 1 each | Buttons (debounced) |
| `I_SW1`–`I_SW4` | 1 each | Toggle switches |
| `O_LED7SEG3`–`O_LED7SEG0` | 4 each | Digit values |
| `O_LEDDOTS` | 4 | Decimal points |
| `O_LEDDRVEN` | 4 | Digit enables |

## Modules

| File | Role |
|---|---|
| `FPGA_TOP.v` | Top module |
| `SYSCOM.v` | 100 MHz → 390.625 kHz clock, reset sync |
| `BTN.v` | Button sync and debounce |
| `CONTROL.v` | State machine and counters |
| `DRV7SEGX4.v` | 7-segment driver |
| `LED16.v` | LEDs (all off) |
| `TB_CONTROL.v` | Testbench |

## Design notes

- One clock; timings are enable pulses with thresholds derived from `CLK_HZ`.
- Switches go through a 2-FF synchronizer.
- The spin has its own counter, so speed changes don't affect the win flashing.

## Environment

- [BASYS3](https://digilent.com/reference/programmable-logic/basys-3/start)
- Vivado 2023.1

<img src="image/BASYS3.jpg" width="60%">
