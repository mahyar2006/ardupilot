# EWBH743 SPI4 early-watchdog bench build

Development-only experimental firmware for EWB-STM32H743-NANO-FULL V6.0.
Not approved for flight. Hardware execution of this revision remains unverified.

Hardware diagnostics caught IWDG1 reset at the reset vector with RCC_RSR
0x04460000 while USART1 remained uninitialized. LittleFS had mounted
successfully and the main thread was reading SPI4 flash.

This variant enables the existing HAL_EARLY_WATCHDOG_INIT option.
The compiled HAL entry initializes and pats the watchdog before USB and main_loop.
It uses the standard 2048 ms watchdog timeout and existing expected-delay handling.
Compared with EWBH743-SPI4-Bench, the board configuration adds this one define.

Internal application origin is 0x08000000. The last 256 KiB is excluded from
the link region. Initial MSP is 0x24000600. HSE is 25 MHz.
Temporary APJ board ID is 65534. HAL_PWM_COUNT is 0.
SPI4 W25Q64 CS is PE4, MPU6500 CS is PA4. MPU orientation is provisional.
Parameters use /APM/ArduCopter.stg on LittleFS, with automatic format disabled.
The included LittleFS patch and hwdef reproduce the configuration from base
7250f9d47a89c7859b63f09d18a1c401a9358657.

Build used GNU Arm GCC 10.2.1 and Waf debug mode.
Final build completed without compiler warnings or errors.
The build reports No APP_DESCRIPTOR found.
Flash usage is 1515244 bytes. Data is 2936 bytes and BSS is 116108 bytes.
Runtime stack and heap use remains unmeasured.

The ELF is compressed for exact future symbol lookup. Earlier binaries use
different symbol addresses. AI-assisted configuration and validation.
