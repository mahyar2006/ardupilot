#!/usr/bin/env bash
# AI-assisted bench diagnostic. PA4=IMU CS, PE4=flash CS,
# PE2=SCK, PE5=MISO, PE6=MOSI. Temporary sensor configuration, no flash writes.
set -euo pipefail
umask 077
lsusb -d 0483:3748 || { echo STLINK_NOT_VISIBLE; exit 1; }
out=$(mktemp -d /tmp/ewbh743-mpu-samples.XXXXXX)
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
proc sensor_read {addr count} {
    mww 0x58020018 0x00100000
    transfer [expr {$addr | 0x80}]
    set data {}
    for {set j 0} {$j < $count} {incr j} {lappend data [transfer 0]}
    mww 0x58020018 0x10
    return $data
}
proc sensor_write {addr value} {
    mww 0x58020018 0x00100000
    transfer $addr
    transfer $value
    mww 0x58020018 0x10
    if {[lindex [sensor_read $addr 1] 0] != $value} {error "Sensor register readback mismatch at $addr"}
}
proc signed16 {hi lo} {
    set v [expr {($hi << 8) | $lo}]
    if {$v >= 32768} {incr v -65536}
    return $v
}
set sensor_saved 0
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
    set id [lindex [sensor_read 0x75 1] 0]
    echo [format "MPU_WHO_AM_I=0x%02X" $id]
    if {$id != 0x70} {error "Expected MPU6500; no sensor configuration written"}
    foreach addr {0x6b 0x6c 0x1b} {set sensor_old($addr) [lindex [sensor_read $addr 1] 0]}
    if {$sensor_old(0x6b) & 0x80} {error "Sensor reset in progress"}
    set sensor_saved 1
    sensor_write 0x6b 0x01
    sensor_write 0x6c [expr {$sensor_old(0x6c) & ~7}]
    sensor_write 0x1b 0x00
    sleep 500
    echo HOLD_SENSOR_STILL
    for {set n 1} {$n <= 12} {incr n} {
        if {$n == 4} {echo ROTATE_SENSOR_GENTLY_NOW; sleep 1500}
        set bytes [sensor_read 0x43 6]
        set x [signed16 [lindex $bytes 0] [lindex $bytes 1]]
        set y [signed16 [lindex $bytes 2] [lindex $bytes 3]]
        set z [signed16 [lindex $bytes 4] [lindex $bytes 5]]
        echo [format "SAMPLE_%02d RAW_X=%d RAW_Y=%d RAW_Z=%d DPS_X=%.2f DPS_Y=%.2f DPS_Z=%.2f" $n $x $y $z [expr {$x/131.0}] [expr {$y/131.0}] [expr {$z/131.0}]]
        sleep 500
    }
} reason]
if {$sensor_saved} {
    if {[catch {
        mww 0x58020018 0x10
        foreach addr {0x1b 0x6c 0x6b} {sensor_write $addr $sensor_old($addr)}
        echo SENSOR_REGISTERS_RESTORED
    } why]} {set failed 1; set reason "Sensor restore failed: $why"}
}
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
if {$failed} {echo "STOP: $reason"} else {echo SAMPLE_TEST_COMPLETE_CORE_HALTED}
shutdown
if {$failed} {error "MPU sample diagnostic incomplete"}
TCL
timeout -k 3s 90s openocd \
  -f interface/stlink.cfg -c 'transport select hla_swd' \
  -f target/stm32h7x_dual_bank.cfg \
  -c 'adapter speed 100; gdb_port disabled; tcl_port disabled; telnet_port disabled' \
  -f "$out/read-id.tcl" 2>&1 | tee "$out/openocd.log"
