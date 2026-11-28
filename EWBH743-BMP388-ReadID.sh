#!/usr/bin/env bash
# Bench diagnostic for the exact EWBH743-SPI4-BARO binary ce80ae8e4e.
# One reset, register-ID reads, temporary RAM address override then restoration.
set -euo pipefail
umask 077
lsusb -d 0483:3748 || { echo STLINK_NOT_VISIBLE; exit 1; }
out=$(mktemp -d /tmp/ewbh743-baro-id.XXXXXX)
echo "Logs: $out"
cd "$out"
cat > read-id.tcl <<'TCL'
set restore_needed 0
set bp_added 0
proc core_reg {name} {return [lindex [reg $name force] end]}
proc check_ram {addr count} {
    if {($addr & 3) || $addr < 0x24000000 || $addr+$count > 0x24080000} {
        error "Unexpected object or stack pointer"
    }
}
proc capture {label} {
    if {[core_reg pc] != 0x08105a8c} {error "CPU did not reach ID read return"}
    set ok [core_reg r0]
    echo [format "%s READ_OK=%d" $label $ok]
    if {$ok == 1} {
        set stack [core_reg sp]
        check_ram $stack 4
        set id [lindex [read_memory [expr {$stack+3}] 8 1] 0]
        echo [format "%s CHIP_ID=0x%02x" $label $id]
    }
}
set failed [catch {
    init
    halt 3000
    if {[lindex [read_memory 0x08105a8c 32 1] 0] != 0xb1304605 ||
        [lindex [read_memory 0x08105a7e 16 1] 0] != 0x2301} {
        error "Firmware signature mismatch"
    }
    reset halt
    bp 0x08105a8c 2 hw
    set bp_added 1
    resume
    wait_halt 15000
    capture ADDR_76
    set object [core_reg r4]
    check_ram $object 44
    set device [lindex [read_memory [expr {$object+40}] 32 1] 0]
    check_ram $device 48
    set address_field [expr {$device+45}]
    set original [lindex [read_memory $address_field 8 1] 0]
    if {$original != 0x76} {error "Unexpected device address"}
    set restore_needed 1
    mwb $address_field 0x77
    if {[lindex [read_memory $address_field 8 1] 0] != 0x77} {error "RAM address change failed"}
    # Same function frame and held semaphore. Re-run its register-0 read.
    resume 0x08105a7e
    wait_halt 15000
    capture ADDR_77
} reason]
if {$restore_needed} {
    if {[catch {
        halt 3000
        mwb $address_field $original
        if {[lindex [read_memory $address_field 8 1] 0] != $original} {
            error "RAM restore mismatch"
        }
        echo RAM_ADDRESS_RESTORED
    } restore_error]} {
        echo "STOP: $restore_error"
        set failed 1
    }
}
if {$bp_added} {catch {rbp 0x08105a8c}}
if {$failed} {
    echo "STOP: $reason"
} else {
    echo ID_CHECK_COMPLETE_CORE_HALTED
}
shutdown
if {$failed} {error "ID check incomplete"}
TCL
timeout -k 3s 50s openocd -f interface/stlink.cfg -c 'transport select hla_swd' \
  -f target/stm32h7x_dual_bank.cfg \
  -c 'adapter speed 100; gdb_port disabled; tcl_port disabled; telnet_port disabled' \
  -f read-id.tcl 2>&1 | tee openocd.log
grep -Fx ID_CHECK_COMPLETE_CORE_HALTED openocd.log
