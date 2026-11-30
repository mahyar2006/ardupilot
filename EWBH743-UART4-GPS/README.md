# EWBH743 UART4 GPS bench build

AI-assisted experimental bench firmware. NOT APPROVED FOR FLIGHT.
No motor outputs; no safety checks disabled; no automatic flashing or merging.

## Change

Source: dev/ewbh743-uart4-gps, commit ec711c249502775fa6aaa757cc7baf7f021330b9.
Parent working I2C1 bench configuration: ae3bc35cb30d615ee48c3ce6721c925c9fdf23a3.
Append UART4 to SERIAL_ORDER OTG1 USART1 UART4. Existing serial ports retain
numbering: SERIAL0=USB, SERIAL1=CP2104/USART1, SERIAL2=new GPS/UART4.
Default SERIAL2_PROTOCOL=5 (GPS), SERIAL2_BAUD=38 (38400 baud).
Default GPS1_TYPE=1 (AUTO) and GPS_AUTO_CONFIG=1 are inherited from ArduPilot.
Saved parameters can override these defaults; inspect them after programming.
SERIAL2_OPTIONS should be 0 for standard non-inverted full-duplex UART.
GPS auto-configuration scans baud rates and may configure the receiver faster.
Do not change SERIAL1 to GPS or disable ARMING_CHECK.

## Wiring correction

The earlier physical connector pin advice 37/38 was incorrect.
Magnified schematic wire endpoints confirm PH13=PORT2 pin39 and PH14=pin40.
GPS TX must connect to pin40; GPS RX to pin39. Firmware GPIO selection was
already PH13/PH14, so the existing binary needs no change for this correction.
Disconnect power before moving wires. Verify reception on corrected wiring
before trying another UART. The unchanged binary remains a bench-only image.

## Wiring and scope of verification

GPS TX -> PH14/UART4_RX, PORT2 pin 40, AF8.
GPS RX -> PH13/UART4_TX, PORT2 pin 39, AF8.
GPS GND -> common ground (e.g. PORT1 pin 47).
GPS module VCC -> verified regulated 5V supply. User reports 3.3V UART logic.
Bare NEO-M8N chip power must not be confused with the module's 5V input.
PH13/14 are also LCD_G2/G3; keep the display disconnected.
The schematic and STM32 AF mapping were checked. GPS communication, baud rate,
receiver authenticity and satellite reception are not yet verified on hardware.

BMP388 remains I2C1 PB8/PB9 (PORT2 pins 11/12), logical bus 0, address 0x76.
MPU6500 remains SPI4 PE2/PE5/PE6 with PA4 CS, provisional ROTATION_NONE.
SPI flash remains PE4 CS with LittleFS parameter storage; autoformat disabled.
HSE remains 25 MHz, AXI startup stacks and early watchdog init preserved.
HAL_PWM_COUNT=0. No motor pins or flight-safety overrides were added.

## Build and memory

GNU Arm GCC 10.2.1, debug build. See build.log/configure.log and memory.txt.
Build message `No APP_DESCRIPTOR found` remains; this is a standalone bench image.
Optional rsync was not found during configure; configure/build succeeded.
No bootloader is included. Application origin is 0x08000000.
Link range is 0x08000000..0x081BFFFF; sectors 14/15 are excluded.
APJ temporary board ID is 65534. Do not treat it as a production board identity.
Binary vector/bounds and APJ payload identity are checked offline.
RAM/heap high-water usage remains unmeasured. GNU size aggregate BSS includes
NOLOAD heap and flash crash-log reservations; see section sizes in memory.txt.

Generated DMA allocation (all unique):
SPI4 RX DMA2 stream1, TX DMA1 stream2;
UART4 RX DMA1 stream1, TX DMA1 stream3;
USART1 RX DMA1 stream0, TX DMA1 stream4.
SHARED_DMA_MASK=0; I2C1 has no DMA allocation. Some stream assignments changed
from the previous build as the generator allocated UART4; runtime validation
must include existing telemetry, IMU and storage as well as GPS.

## Reproduction and bench follow-up

Build inputs and actual module commits are recorded in build-inputs.json.
With complete modules and GCC 10.2.1:
./waf configure --board EWBH743-SPI4-BARO --debug
./waf copter
The cloud used --no-submodule-update only because modules were already available;
this option is not a fix for incomplete WSL submodules.

Keep motors disconnected. Preserve existing firmware and flash backups.
The BIN is a standalone application at 0x08000000, not a combined bootloader HEX.
After a reviewed programming operation, verify the complete image before running.
Check SERIAL2_PROTOCOL=5, SERIAL2_BAUD=38, SERIAL2_OPTIONS=0, GPS1_TYPE=1,
GPS_AUTO_CONFIG=1; write only necessary changes and reboot.
Receiver detection / GPS No Fix differs from GPS 3D Fix. Test outdoors with a
clear sky and antenna facing upward. Report startup Messages, satellite count,
HDOP and fix status. Calibration/compass/RC remain separate unfinished tasks.
Old firmware-specific debugger addresses must not be reused with this ELF.
