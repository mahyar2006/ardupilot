/* generated ldscript.ld */
MEMORY
{
    flash : org = 0x08000000, len = 1792K
    ram0  : org = 0x24000000, len = 524288
}

INCLUDE common.ld
