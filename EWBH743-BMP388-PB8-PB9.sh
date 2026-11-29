#!/usr/bin/env bash
# AI-assisted bench diagnostic. Alternate test wiring: PORT2 pin 11 PB8=SCL, pin 12 PB9=SDA.
# Software I2C, open-drain GPIO with weak internal pull-ups for this slow bench test.
# No flash writes. Disconnect other equipment on PB8/PB9; power module from 3.3V.
set -euo pipefail
umask 077
lsusb -d 0483:3748 || { echo STLINK_NOT_VISIBLE; exit 1; }
out=$(mktemp -d /tmp/ewbh743-bmp-pb8-pb9.XXXXXX)
echo "Logs: $out"
cat > "$out/test.tcl" <<'TCL'
proc rd {addr} {return [lindex [read_memory $addr 32 1] 0]}
proc scl_low {} {mww 0x58020418 0x01000000}
proc sda_low {} {mww 0x58020418 0x02000000}
proc sda_release {} {mww 0x58020418 0x200}
proc sda_read {} {return [expr {([rd 0x58020410] >> 9) & 1}]}
proc scl_high {} {
    mww 0x58020418 0x100
    for {set i 0} {$i < 20} {incr i} {
        if {[rd 0x58020410] & 0x100} {return}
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
    mww 0x580244e0 [expr {$clk | 0x2}]
    rd 0x580244e0
    set mode [rd 0x58020400]
    set otype [rd 0x58020404]
    set pulls [rd 0x5802040c]
    set output [expr {[rd 0x58020414] & 0x300}]
    set saved 1
    mww 0x58020418 0x300
    mww 0x58020404 [expr {$otype | 0x300}]
    mww 0x5802040c [expr {($pulls & ~0xf0000) | 0x50000}]
    mww 0x58020400 [expr {($mode & ~0xf0000) | 0x50000}]
    scl_high
    if {![sda_read]} {error "SDA held LOW; check bus before continuing"}
    echo BUS_IDLE_SCL_1_SDA_1
    echo TEST_BUS_PB8_SCL_PB9_SDA
    test_bmp 0x76
    test_bmp 0x77
} reason]
if {$saved} {
    if {$failed} {catch {stop_bus}}
    if {[catch {
        mww 0x58020418 0x300
        mww 0x58020400 $mode
        mww 0x58020404 $otype
        mww 0x5802040c $pulls
        mww 0x58020418 [expr {$output | ((0x300 & ~$output) << 16)}]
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
