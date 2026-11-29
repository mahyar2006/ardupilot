#!/usr/bin/env bash
# AI-assisted bench diagnostic. I2C2 wiring: PH4=SCL, PH5=SDA.
# Software I2C with open-drain GPIO; no flash/EEPROM data writes.
set -euo pipefail
umask 077
lsusb -d 0483:3748 || { echo STLINK_NOT_VISIBLE; exit 1; }
out=$(mktemp -d /tmp/ewbh743-bmp-simple.XXXXXX)
echo "Logs: $out"
cat > "$out/test.tcl" <<'TCL'
proc rd {addr} {return [lindex [read_memory $addr 32 1] 0]}
proc scl_low {} {mww 0x58021c18 0x00100000}
proc sda_low {} {mww 0x58021c18 0x00200000}
proc sda_release {} {mww 0x58021c18 0x20}
proc sda_read {} {return [expr {([rd 0x58021c10] >> 5) & 1}]}
proc scl_high {} {
    mww 0x58021c18 0x10
    for {set i 0} {$i < 20} {incr i} {
        if {[rd 0x58021c10] & 0x10} {return}
        sleep 1
    }
    error "SCL held LOW"
}
proc start_bus {} {
    sda_release
    scl_high
    if {![sda_read]} {error "SDA held LOW before START"}
    sda_low
    scl_low
}
proc stop_bus {} {
    scl_low
    sda_low
    scl_high
    sda_release
    if {![sda_read]} {error "SDA held LOW after STOP"}
}
proc send_byte {value} {
    for {set bit 7} {$bit >= 0} {incr bit -1} {
        if {$value & (1 << $bit)} {sda_release} else {sda_low}
        scl_high
        scl_low
    }
    sda_release
    scl_high
    set ack [expr {![sda_read]}]
    scl_low
    return $ack
}
proc read_last_byte {} {
    sda_release
    set value 0
    for {set bit 0} {$bit < 8} {incr bit} {
        scl_high
        set value [expr {($value << 1) | [sda_read]}]
        scl_low
    }
    # NACK the single returned byte, then caller sends STOP.
    sda_release
    scl_high
    scl_low
    return $value
}
proc test_bmp {address} {
    set label [format "BMP_ADDR_%02X" $address]
    start_bus
    if {![send_byte [expr {$address << 1}]]} {
        stop_bus
        echo "$label NO_ACK"
        return
    }
    if {![send_byte 0]} {stop_bus; echo "$label REGISTER_POINTER_NACK"; return}
    start_bus
    if {![send_byte [expr {($address << 1) | 1}]]} {
        stop_bus
        echo "$label READ_ADDRESS_NACK"
        return
    }
    set id [read_last_byte]
    stop_bus
    echo [format "%s CHIP_ID=0x%02X" $label $id]
}
set saved 0
set clocks_saved 0
set failed [catch {
    init
    reset halt
    set clk [rd 0x580244e0]
    set clocks_saved 1
    mww 0x580244e0 [expr {$clk | 0x80}]
    rd 0x580244e0
    set mode [rd 0x58021c00]
    set otype [rd 0x58021c04]
    set output [expr {[rd 0x58021c14] & 0x30}]
    set saved 1
    mww 0x58021c18 0x30
    mww 0x58021c04 [expr {$otype | 0x30}]
    mww 0x58021c00 [expr {($mode & ~0xf00) | 0x500}]
    scl_high
    if {![sda_read]} {error "SDA held LOW; check bus before continuing"}
    echo BUS_IDLE_SCL_1_SDA_1
    # Current-address EEPROM read: no memory address/data writes.
    start_bus
    if {[send_byte 0xa1]} {
        set byte [read_last_byte]
        stop_bus
        echo EEPROM_50_ACK
    } else {stop_bus; echo EEPROM_50_NO_ACK}
    test_bmp 0x76
    test_bmp 0x77
} reason]
if {$saved} {
    if {$failed} {catch {stop_bus}}
    if {[catch {
        mww 0x58021c18 0x30
        mww 0x58021c00 $mode
        mww 0x58021c04 $otype
        mww 0x58021c18 [expr {$output | ((0x30 & ~$output) << 16)}]
        echo GPIO_RESTORED
    } why]} {set failed 1; set reason "GPIO restore failed: $why"}
}
if {$clocks_saved} {
    if {[catch {mww 0x580244e0 $clk} why]} {set failed 1; set reason "Clock restore failed: $why"}
}
if {$failed} {echo "STOP: $reason"} else {echo BUS_TEST_COMPLETE_CORE_HALTED}
shutdown
if {$failed} {error "I2C diagnostic incomplete"}
TCL
timeout -k 3s 60s openocd \
  -f interface/stlink.cfg -c 'transport select hla_swd' \
  -f target/stm32h7x_dual_bank.cfg \
  -c 'adapter speed 100; gdb_port disabled; tcl_port disabled; telnet_port disabled' \
  -f "$out/test.tcl" 2>&1 | tee "$out/openocd.log"
