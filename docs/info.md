## How it works

SiliconForge contains two timed I/O processors. Each executes a writable 64-word program with explicit pin operations, delays, level waits, branches, shifts and byte queues. A serial host loads and verifies images. Both processors can start together and run independently. The selected clock target is 60 MHz.

UI0, UI1 and UI2 accept active-low select, clock and data from the programming host. UO0 returns data. The programs can read UI3–7 and UIO0–7, drive UO1–7, and independently enable UIO0–7. Open-drain mode makes a high request release a bidirectional line. Conflicting output masks prevent startup.

## How to test

Select the project, idle UI0 high and UI1 low, pulse active-low reset for several clocks and reload after every power loss. Use SPI mode 0, MSB first, at 1 MHz to start. Send one four-byte frame per select pulse. To hold UIO0 high, send these hexadecimal frames in order.

```text
01 00 00 00
02 00 20 00
02 01 00 00
03 00 00 01
05 00 00 09
```

Read status with `08 00 00 00`. Expect `40 20` in the final two bytes. Release the pin with `01 00 00 00`. The repository includes a Python assembler, host driver, programming guide, and examples for SPI controller and target, I²C, UART, PS/2 receive, JTAG and Manchester signaling. Run `make test` for the headless RTL tests.

## External hardware

Provide a digital programming host, common ground and compatible I/O levels. The demo board uses 3.3 V I/O. UO0 is continuously driven. Use separate external pull-ups for I²C SDA and SCL. Connect a suitable target or logic analyzer for each demonstration. Use a dedicated SPI target return wire. For PS/2 receive, connect clock to UIO5 and data to UIO6 with suitable pull-ups and translate 5 V levels to 3.3 V. Never connect two push-pull outputs together.
