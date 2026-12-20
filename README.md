# FPGA Slot Counter

**A 4-digit counter and slot machine on the BASYS3 7-segment display, written in Verilog.**

## Overview

Five modes on one board: up counter, down counter, Gray code counter, Johnson counter, and a slot machine with adjustable spin speed.

## Environment

- FPGA: [BASYS3 Artix-7 FPGA Board](https://digilent.com/reference/programmable-logic/basys-3/start)
- IDE: [Vivado 2023.1](https://japan.xilinx.com/support/download/index.html/content/xilinx/ja/downloadNav/vivado-design-tools/archive.html)
- Text Editor: [VSCode](https://code.visualstudio.com/)

<img src = "image/BASYS3.jpg" width="70%">

## I/O interface

### `CONTROL` module interface

| Port | Direction | Width | Description |
|---|---|---|---|
| `I_RESET` | input | 1 | Resets the module when `1` |
| `I_CLK` | input | 1 | 390.625 kHz clock |
| `I_BTNU` `I_BTNL` `I_BTNC` `I_BTNR` `I_BTND` | input | 1 each | Push buttons, `1` while pressed (debounced by `BTN.v`) |
| `I_SW1` `I_SW2` `I_SW3` `I_SW4` | input | 1 each | Toggle switches, `1` while on |
| `O_LED7SEG3` – `O_LED7SEG0` | output | 4 each | Value shown on each 7-segment digit |
| `O_LEDDOTS` | output | 4 | Decimal point of each digit, 1 bit per digit |
| `O_LEDDRVEN` | output | 4 | Turns each digit on or off, 1 bit per digit |

### Board pins

| Port | BASYS3 pin | Use |
|---|---|---|
| `RESET` | SW0 (V17) | Reset |
| `CLK` | W5 | 100 MHz clock |
| `BTNU` / `BTND` | Up / Down buttons | Change a digit (SET), change spin speed (SLOT) |
| `BTNL` / `BTNR` | Left / Right buttons | Select a digit (SET) |
| `BTNC` | Center button | Start / confirm / stop |
| `SW1` | SW15 (R2) | Gray code counter mode |
| `SW2` | SW14 (T1) | Johnson counter mode |
| `SW3` | SW13 (U1) | Down counter mode |
| `SW4` | SW12 (W2) | Slot machine mode |

## How to use

From `IDLE`, press `BTNC` to set the start value, or turn on one of `SW1`–`SW4` to start a mode. If more than one switch is on, the lowest number wins. Turn the switch off to go back to `IDLE`.

| Mode | How it works |
|---|---|
| SET (`SET3`–`SET0`) | `BTNL` / `BTNR` select a digit, `BTNU` / `BTND` change it (0–9). The selected digit stays lit, the others blink. `BTNC` starts the up counter. |
| Up counter (`COUNT`) | Counts up in decimal every 0.5 s, 9999 → 0000. `BTNC` goes back to `IDLE`. |
| Down counter (`DOWNCOUNT`) | Counts down in decimal every 0.5 s, 0000 → 9999. |
| Gray code counter (`GRAY`) | A 4-bit Gray code, one bit per digit, steps every 0.5 s. |
| Johnson counter (`JOHNSON`) | A 4-bit Johnson counter, one bit per digit, steps every 0.5 s. |
| Slot machine (`SLOT`) | Starts at `0369` and spins. Each `BTNC` stops one digit, from left to right; the dot marks the next digit to stop. If all four digits match, the display flashes for about 3 s; either way it then starts again. `BTNU` / `BTND` change the spin speed in 4 steps: 0.5 s, 0.25 s (default), 0.125 s, 0.0625 s per step. |

## State Transition Diagram

<img src = "image/state%20transition%20diagram.png">

The source of the diagram is `image/state transition diagram.svg`.

## Modules

| File | Role |
|---|---|
| `FPGA_TOP.v` | Top module |
| `SYSCOM.v` | Divides the 100 MHz clock by 256 (390.625 kHz) and synchronizes the reset |
| `BTN.v` | Button input: synchronizes and debounces (samples every 5 ms, accepts a press after two samples in a row) |
| `CONTROL.v` | State machine and the counters for each mode |
| `DRV7SEGX4.v` | Drives the 4-digit 7-segment display |
| `LED16.v` | LED output (all off) |
| `TB_CONTROL.v` | Testbench for `CONTROL` |

## Design notes

- Everything runs on one clock. The 0.5 s, 0.1 s, and spin timings are enable pulses from counters, not divided clocks. The thresholds are computed from `CLK_HZ`.
- Buttons are debounced in `BTN.v`; `CONTROL.v` only detects the rising edge.
- `SW1`–`SW4` go through a 2-stage flip-flop synchronizer before the state machine uses them.
- The spin speed has its own counter, so changing it does not affect the win flashing or the win/lose display time.
