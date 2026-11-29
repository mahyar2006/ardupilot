# EWBH743 BMP388 on I2C1 — BENCH ONLY

AI-assisted experimental firmware. NOT APPROVED FOR FLIGHT. No motor outputs.
No automatic flashing, merging, parameter erasure, or external flash formatting.

## Change and hardware evidence

Source branch: dev/ewbh743-bmp388-i2c1
Source commit: ae3bc35cb30d615ee48c3ce6721c925c9fdf23a3
Base: 7250f9d47a89c7859b63f09d18a1c401a9358657

Move BMP388 from I2C2 PH4/PH5 to I2C1 PB8/PB9, AF4, with GPIO pull-ups.
ArduPilot logical bus 0 now maps to I2C1; BARO BMP388 I2C:0:0x76.
SCL = PORT2 pin 11 (PB8); SDA = PORT2 pin 12 (PB9).
Use module 3.3V power and common ground; INT unused.
Disconnect any other equipment using DCMI_D6/D7 on these pins.
Waveshare five-pin connector is valid for I2C; follow labels, not cable colors.

The user obtained CHIP_ID=0x50 at 0x76 with a GPIO I2C diagnostic on
PB8/PB9. Both addresses failed on PH4/PH5 while the onboard EEPROM replied.
The cause of that difference is unresolved. The successful GPIO test used weak
internal pull-ups and slow bit timing; hardware I2C at the configured 100 kHz
still needs validation, including line rise times/pull-ups and pressure samples.
MPU6500 identity 0x70 and motion-dependent gyro readings were verified by the
user with GPIO SPI. ArduPilot SPI4/DMA and accelerometer operation remain to test.

## Preserved bench configuration

STM32H743, HSE 25 MHz, AXI startup stacks, standalone origin 0x08000000.
Temporary board ID 65534; bootloader flashing disabled; no bootloader included.
HAL_PWM_COUNT=0 and HAL_USE_PWM=FALSE; watchdog remains enabled with early init.
MPU6500: SPI4 PE2 SCK / PE5 MISO / PE6 MOSI / PA4 CS; ROTATION_NONE provisional.
Onboard W25Q64: SPI4 PE4 CS, LittleFS parameters, automatic format disabled.
Previously reviewed LittleFS compact-threshold/format guards are preserved.
No safety-check bypasses added. No existing stored parameters changed offline.

## Build and memory

GNU Arm GCC 10.2.1; debug ArduCopter build succeeded in 1m57.645s.
No compiler warning/error lines. Build reports `No APP_DESCRIPTOR found`.
Configure reports optional rsync unavailable; configure/build succeeded.
Binary: 1,515,296 bytes including alignment padding.
Waf: text 1,512,356; data 2,936; BSS 116,108; flash used 1,515,292 bytes.
Waf free flash: 319,712 bytes (also reserved as .crash_log by linker).
Actual ELF AXI sections: .data 2,840; .bss 107,400; .mstack 1,536;
.pstack 7,168; .heap 405,344 bytes. Heap use and runtime high-water marks unknown.
Do not interpret GNU size's aggregate BSS as physical RAM usage: it includes
NOLOAD .heap and flash .crash_log reservations.

Link flash: 0x08000000..0x081BFFFF (1792 KiB).
Excluded final 256 KiB: 0x081C0000..0x081FFFFF.
Initial MSP 0x24000600; reset vector 0x08000D8D.
Last BIN byte 0x08171F1F. Vector and bounds assertions passed.
SPI4 RX DMA2 stream1; TX DMA1 stream1. USART1 RX DMA1 stream0;
TX DMA1 stream2. No shared streams; I2C1 has no DMA allocation.

## Reproduce

Check out the source commit with its complete Git submodules and GCC 10.2.1.
Run `./waf configure --board EWBH743-SPI4-BARO --debug`, then `./waf copter`.
Cloud used existing pinned submodule directories and --no-submodule-update;
that flag is not a remedy for missing local submodules.

## Hardware follow-up

Keep the verified PB8/PB9 wiring, motors disconnected, and one power source.
The BIN is a standalone application, not a combined application/bootloader HEX.
Only use after reviewing the bench image and ensuring backup/recovery access.
After programming, verify the entire image and reset/run normally. Check whether
Baro initialization succeeds, pressure/temperature are plausible, and gyro/accel
streams update. Successful compilation is not hardware or flight approval.
Old firmware-specific debugger addresses must not be reused with this ELF.
