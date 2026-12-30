; Baseline Mandelbrot plot for the Neo6502: 32x22 character cells,
; 15 iterations, 8.8 fixed point, using the shared 6502 code.
; Each cell is a space with the iteration count as its background colour.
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

start:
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

   lda #FG_COLOR           ; restore normal text colours
   sta API_PARAMETERS+0
   stz API_PARAMETERS+1
   API_CALL API_GROUP_CONSOLE, API_FN_SET_TEXT_COLOR

; Wait for a key, since returning to BASIC clears the screen
@wait:
   N6_GETC
   lda API_PARAMETERS+0
   beq @wait

; Return to BASIC: this program loads at $0800, over NeoBASIC, so BASIC must
; be reloaded from flash, which the kernel's start routine (in ROM) does.
   jmp KernelStart
