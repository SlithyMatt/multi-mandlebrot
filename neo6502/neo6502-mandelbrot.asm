; Baseline Mandelbrot plot for the Neo6502: 32x22 character cells,
; 15 iterations, 8.8 fixed point, using the shared 6502 code.
; Each cell is a space with the iteration count as its background colour.
; The time taken, from the 100 Hz system timer, is printed below the plot.
; Define MAND_N6API to do the maths in floating point with the kernel Math
; API (mandelbrot_n6api.asm) instead, or MAND_N6API_OPT for the optimized
; version of that (mandelbrot_n6api_opt.asm).

   jmp start

.include "n6apimacros.inc"
.ifdef MAND_N6API_OPT
.include "mandelbrot_n6api_opt.asm"
.elseif .defined(MAND_N6API)
.include "mandelbrot_n6api.asm"
.else
.include "../6502/mandelbrot.asm"
.endif

CR          = $0D
SPACE       = $20
FG_COLOR    = 7      ; white, as BASIC leaves it
KernelStart = $FC00  ; kernel power-on code: reloads BASIC and cold starts it

; 16 bits of timer ticks is enough for 655 seconds
start_ticks:   .res 2
ticks:         .res 2

time_prefix:   .asciiz "Time = "
time_suffix:   .asciiz " seconds"
powers_lo:     .byte <10000, <1000, <100, <10, <1
powers_hi:     .byte >10000, >1000, >100, >10, >1

; Print ticks as seconds with two decimal places
print_time:
   N6_PUTS time_prefix
   ldx #0                  ; X = power of ten
   ldy #0                  ; Y = nonzero once a digit has been printed
@digit:
   phy
   ldy #'0'
@subtract:
   sec
   lda ticks
   sbc powers_lo,x
   pha
   lda ticks+1
   sbc powers_hi,x
   bcc @done               ; borrowed: this digit is complete
   sta ticks+1
   pla
   sta ticks
   iny
   bra @subtract
@done:
   pla
   tya                     ; A = digit character
   ply
   cpx #2                  ; always print from the units of seconds on
   bcs @print
   cmp #'0'
   bne @print
   cpy #0
   beq @next               ; skip a leading zero
@print:
   N6_PUTC_A
   ldy #1
   cpx #2
   bne @next
   N6_PUTC '.'
@next:
   inx
   cpx #5
   bne @digit
   N6_PUTS time_suffix
   rts

start:
   API_CALL API_GROUP_SYSTEM, API_FN_TIMER
   lda API_PARAMETERS+0
   sta start_ticks
   lda API_PARAMETERS+1
   sta start_ticks+1
   API_CALL API_GROUP_CONSOLE, API_FN_CLEAR_SCREEN
   ldx #0
   ldy #0
@loop:
   jsr mand_get            ; A = iterations (0 to MAND_MAX_IT-1)
   sta API_PARAMETERS+1    ; background = iterations
   lda #FG_COLOR
   sta API_PARAMETERS+0
   API_CALL API_GROUP_CONSOLE, API_FN_SET_TEXT_COLOR
   N6_PUTC SPACE
   inx
   cpx #MAND_WIDTH
   bne @loop
   N6_PUTC CR              ; next row
   ldx #0
   iny
   cpy #MAND_HEIGHT
   bne @loop

   API_CALL API_GROUP_SYSTEM, API_FN_TIMER
   sec
   lda API_PARAMETERS+0
   sbc start_ticks
   sta ticks
   lda API_PARAMETERS+1
   sbc start_ticks+1
   sta ticks+1

   lda #FG_COLOR           ; restore normal text colours
   sta API_PARAMETERS+0
   stz API_PARAMETERS+1
   API_CALL API_GROUP_CONSOLE, API_FN_SET_TEXT_COLOR
   jsr print_time

; Wait for a key, since returning to BASIC clears the screen
@wait:
   N6_GETC
   lda API_PARAMETERS+0
   beq @wait

; Return to BASIC: this program loads at $0800, over NeoBASIC, so BASIC must
; be reloaded from flash, which the kernel's start routine (in ROM) does.
   jmp KernelStart
