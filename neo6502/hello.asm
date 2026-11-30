jmp start

.include "n6apimacros.inc"

hello_msg:
.asciiz "Hello, World!"

CR = $0D
KernelStart = $FC00 ; kernel power-on code: reloads BASIC and cold starts it

start:
    N6_PUTS hello_msg
    N6_PUTC CR

; Return to BASIC: this program loads at $0800, over NeoBASIC, so BASIC must
; be reloaded from flash. That can't be done from here, because the reload
; overwrites this code, so let the kernel's start routine (in ROM) do it.
; Jump there directly rather than through the reset vector, which the
; emulator overwrites with the program's start address when loading a .neo.
    jmp KernelStart
