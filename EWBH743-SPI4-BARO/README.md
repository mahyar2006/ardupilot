# EWBH743 MPU6500 and BMP388 bench build

Experimental bench firmware. Not approved for flight.
Hardware identification and measurements for this build remain unverified.

Adds BARO BMP388 I2C:0:0x76 to the prior early-watchdog SPI4 build.
Bus 0 is I2C2 on PH4 SCL and PH5 SDA. Address 0x76 assumes BMP388 SDO tied
to ground with CSB high for I2C. The driver checks the chip ID at runtime.
MPU6500 uses SPI4 PE2/PE5/PE6 and PA4 CS. Sensor orientation remains provisional.
The onboard W25Q64 uses PE4 CS and LittleFS storage at /APM/ArduCopter.stg.
LittleFS automatic format is disabled. Early watchdog initialization is enabled.
HAL_PWM_COUNT is 0. HSE is 25 MHz. Temporary APJ board ID is 65534.

Standalone application origin is 0x08000000. Initial MSP is 0x24000600.
The final 256 KiB of internal flash is excluded from the application link region.
Binary size is 1515288 bytes. Data is 2936 bytes and BSS is 116104 bytes.
Runtime stack and heap usage remains unmeasured.

GNU Arm GCC 10.2.1 debug build completed without compiler warnings or errors.
Build reports No APP_DESCRIPTOR found.
Generated probe, DMA assignments, linker bounds, early watchdog calls and sensor
driver symbols were checked offline. The MCU has not run this build during
these checks. The prior early-watchdog build connected to Mission Planner
and reported a missing barometer.

Reproduction base is 7250f9d47a89c7859b63f09d18a1c401a9358657 plus
littlefs-review.patch and the supplied board definition installed as
libraries/AP_HAL_ChibiOS/hwdef/EWBH743-SPI4-BARO/hwdef.dat.
Build with ./waf configure --board EWBH743-SPI4-BARO --debug, then ./waf copter.
The compressed ELF preserves exact symbols for future debugging.
AI-assisted configuration and offline validation.
