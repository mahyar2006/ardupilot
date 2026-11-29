#!/usr/bin/env bash
# AI-assisted bench diagnostic. PA4=IMU CS, PE4=flash CS,
# PE2=SCK, PE5=MISO, PE6=MOSI. No flash or sensor-register writes.
set -euo pipefail
umask 077
lsusb -d 0483:3748 || { echo STLINK_NOT_VISIBLE; exit 1; }
out=$(mktemp -d /tmp/ewbh743-mpu-id.XXXXXX)
echo "Logs: $out"
cat > "$out/read-id.tcl" <<'TCL'
proc rd {a} {return [lindex [read_memory $a 32 1] 0]}
proc transfer {v} {
    set rx 0
    for {set i 7} {$i >= 0} {incr i -1} {
        # SPI mode 3: falling edge shifts, rising edge samples.
        mww 0x58021018 0x00040000
        if {$v & (1 << $i)} {mww 0x58021018 0x40} else {mww 0x58021018 0x00400000}
        mww 0x58021018 0x4
        set rx [expr {($rx << 1) | (([rd 0x58021010] >> 5) & 1)}]
    }
    return $rx
}
set saved 0
set clocks_saved 0
set failed [catch {
    init
    reset halt
    # Preserve reset-time register state; never resume application here.
    set clk [rd 0x580244e0]
    set clocks_saved 1
    mww 0x580244e0 [expr {$clk | 0x11}]
    rd 0x580244e0
    foreach a {0x58020000 0x58020004 0x58021000 0x58021004} {set old($a) [rd $a]}
    set aout [expr {[rd 0x58020014] & 0x10}]
    set eout [expr {[rd 0x58021014] & 0x54}]
    set saved 1
    # Deassert both chip selects before driving the bus.
    mww 0x58020018 0x10
    mww 0x58021018 0x54
    mww 0x58020004 [expr {$old(0x58020004) & ~0x10}]
    mww 0x58021004 [expr {$old(0x58021004) & ~0x54}]
    mww 0x58020000 [expr {($old(0x58020000) & ~0x300) | 0x100}]
    mww 0x58021000 [expr {($old(0x58021000) & ~0x3f30) | 0x1110}]
    for {set n 1} {$n <= 2} {incr n} {
        mww 0x58020018 0x00100000
        transfer 0xf5
        set id [transfer 0x00]
        mww 0x58020018 0x10
        echo [format "MPU_WHO_AM_I_%d=0x%02X" $n $id]
    }
} reason]
if {$saved} {
    if {[catch {
        mww 0x58020018 0x10
        mww 0x58021018 0x10
        foreach a {0x58020000 0x58021000 0x58020004 0x58021004} {mww $a $old($a)}
        mww 0x58020018 [expr {$aout | ((0x10 & ~$aout) << 16)}]
        mww 0x58021018 [expr {$eout | ((0x54 & ~$eout) << 16)}]
        echo GPIO_RESTORED
    } why]} {set failed 1; set reason "GPIO restore failed: $why"}
}
if {$clocks_saved} {
    if {[catch {mww 0x580244e0 $clk} why]} {set failed 1; set reason "Clock restore failed: $why"}
}
if {$failed} {echo "STOP: $reason"} else {echo ID_TEST_COMPLETE_CORE_HALTED}
shutdown
if {$failed} {error "MPU ID diagnostic incomplete"}
TCL
timeout -k 3s 50s openocd \
  -f interface/stlink.cfg -c 'transport select hla_swd' \
  -f target/stm32h7x_dual_bank.cfg \
  -c 'adapter speed 100; gdb_port disabled; tcl_port disabled; telnet_port disabled' \
  -f "$out/read-id.tcl" 2>&1 | tee "$out/openocd.log"
