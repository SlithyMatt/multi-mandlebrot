; Optimized Mandelbrot iteration for the Neo6502, using the kernel Math API
; for floating point. A drop-in alternative to mandelbrot_n6api.asm (and
; ../6502/mandelbrot.asm): mand_get has the same interface and gives the
; same plot.
;
; Optimizations over mandelbrot_n6api.asm:
; - The Math API register block is at a fixed address, so every register
;   byte is loaded and stored with absolute addressing, instead of (zp),y
;   with offsets read from zero page and Y saved and restored each time.
; - API_PARAMETERS is set once per call, since no Math call here changes it.
; - Calls write the function and command, then wait inline on the command
;   byte, instead of a jsr to the kernel's WaitMessage.
; - Type bytes are set once per call: results always come back as floats,
;   and the divisors are float constants, so REG2 stays a float.
; - The escape test compares the bits of x^2+y^2 with 4.0 on the 6502,
;   instead of a Compare call. Positive IEEE-754 floats order like their
;   bit patterns.
; - 2*x*y doubles x*y by adding 1 to its exponent, instead of a multiply.
;   That is exact, so it gives the same result as multiplying by 2.
; - The first iteration, from x = y = 0, always gives x = x0, y = y0, so the
;   loop starts there with I = 1.
; - y0 is computed only when the row changes.
; - The result of each step is left in REG1 for the next where possible.
; This takes 7 Math calls per iteration, down from 9.
;
; n6apimacros.inc must be included before this file.

.ifndef MAND_XMIN_F32
MAND_XMIN_F32 = $C0200000 ; -2.5
.endif
.ifndef MAND_XMAX_F32
MAND_XMAX_F32 = $40600000 ; 3.5
.endif
.ifndef MAND_YMIN_F32
MAND_YMIN_F32 = $BF800000 ; -1.0
.endif
.ifndef MAND_YMAX_F32
MAND_YMAX_F32 = $40000000 ; 2.0
.endif

.ifndef MAND_WIDTH
MAND_WIDTH = 32
.endif
.ifndef MAND_HEIGHT
MAND_HEIGHT = 22
.endif
.ifndef MAND_WIDTH_F32
MAND_WIDTH_F32 = $42000000 ; 32.0
.endif
.ifndef MAND_HEIGHT_F32
MAND_HEIGHT_F32 = $41B00000 ; 22.0
.endif
.ifndef MAND_MAX_IT
MAND_MAX_IT = 15
.endif

; Escape when x^2+y^2 is greater than 4.0 by more than the Math API's
; Compare tolerance ((|a|+|b|) * 1e-7), as mandelbrot_n6api.asm tests it.
; 4.0 is $40800000 and one step is about 4.8e-7, so the first value it
; counts as greater is $40800002.
MAND_ESCAPE_F32 = $40800001

; Math API register block: type bytes of REG1/REG2 at +0/+1, then
; value byte n of REG1/REG2 at +(n+1)*stride / +(n+1)*stride+1
MAND_MATH_STRIDE = 2
mand_regs:     .res 4*MAND_MATH_STRIDE+2

MAND_R1_TYPE = mand_regs
MAND_R2_TYPE = mand_regs + 1
MAND_R1      = mand_regs + MAND_MATH_STRIDE     ; byte n at MAND_R1 + n*stride
MAND_R2      = mand_regs + MAND_MATH_STRIDE + 1 ; byte n at MAND_R2 + n*stride

mand_xmin:     .dword MAND_XMIN_F32
mand_xmax:     .dword MAND_XMAX_F32
mand_ymin:     .dword MAND_YMIN_F32
mand_ymax:     .dword MAND_YMAX_F32
mand_width:    .dword MAND_WIDTH_F32
mand_height:   .dword MAND_HEIGHT_F32

mand_x0:       .dword 0
mand_y0:       .dword 0
mand_x:        .dword 0
mand_y:        .dword 0
mand_x2:       .dword 0
mand_y2:       .dword 0
mand_last_py:  .byte $FF   ; row y0 was last computed for

.macro MAND_LD reg, addr   ; register = 4 bytes at addr
   lda addr
   sta reg
   lda addr+1
   sta reg+MAND_MATH_STRIDE
   lda addr+2
   sta reg+2*MAND_MATH_STRIDE
   lda addr+3
   sta reg+3*MAND_MATH_STRIDE
.endmacro

.macro MAND_ST1 addr       ; 4 bytes at addr = REG1
   lda MAND_R1
   sta addr
   lda MAND_R1+MAND_MATH_STRIDE
   sta addr+1
   lda MAND_R1+2*MAND_MATH_STRIDE
   sta addr+2
   lda MAND_R1+3*MAND_MATH_STRIDE
   sta addr+3
.endmacro

.macro MAND_LD1_U8 addr    ; REG1 = unsigned byte at addr (type must be int)
   lda addr
   sta MAND_R1
   stz MAND_R1+MAND_MATH_STRIDE
   stz MAND_R1+2*MAND_MATH_STRIDE
   stz MAND_R1+3*MAND_MATH_STRIDE
.endmacro

.macro MAND_CALL func      ; REG1 = REG1 <func> REG2
   .local wait
   lda #func
   sta API_FUNCTION
   lda #API_GROUP_MATH
   sta API_COMMAND
wait:
   lda API_COMMAND
   bne wait
.endmacro

.proc mand_get ; Input:
            ;  X,Y - bitmap coordinates
            ; Output: A - # iterations executed (0 to MAND_MAX_IT-1)
   phx
   phy
   ; The console API shares API_PARAMETERS, so point the Math API at the
   ; register block on every call
   lda #<mand_regs
   sta API_PARAMETERS
   lda #>mand_regs
   sta API_PARAMETERS+1
   lda #MAND_MATH_STRIDE
   sta API_PARAMETERS+2
   lda #MATH_API_FLOAT_TYPE
   sta MAND_R2_TYPE

   cpy mand_last_py
   bne new_row
   jmp x0                  ; same row: y0 is still good
new_row:
   sty mand_last_py
   stz MAND_R1_TYPE
   MAND_LD1_U8 mand_last_py ; REG1 = Y coordinate (int)
   MAND_LD MAND_R2, mand_ymax
   MAND_CALL API_FN_MUL    ; REG1 = Y*Ymax
   MAND_LD MAND_R2, mand_height
   MAND_CALL API_FN_DIV_DEC ; REG1 = Y*Ymax/height
   MAND_LD MAND_R2, mand_ymin
   MAND_CALL API_FN_ADD    ; REG1 = scaled Y
   MAND_ST1 mand_y0
x0:
   stx mand_x0             ; borrow x0 to hold the X coordinate
   stz MAND_R1_TYPE
   MAND_LD1_U8 mand_x0     ; REG1 = X coordinate (int)
   MAND_LD MAND_R2, mand_xmax
   MAND_CALL API_FN_MUL    ; REG1 = X*Xmax
   MAND_LD MAND_R2, mand_width
   MAND_CALL API_FN_DIV_DEC ; REG1 = X*Xmax/width
   MAND_LD MAND_R2, mand_xmin
   MAND_CALL API_FN_ADD    ; REG1 = scaled X
   MAND_ST1 mand_x0

   ; The first iteration gives X = X0, Y = Y0; REG1 holds X
   MAND_ST1 mand_x
   ldy #3
copy_y0:
   lda mand_y0,y
   sta mand_y,y
   dey
   bpl copy_y0

   ldx #1                  ; X = I
loop:                     ; REG1 = X here
   lda MAND_R1             ; REG2 = REG1
   sta MAND_R2
   lda MAND_R1+MAND_MATH_STRIDE
   sta MAND_R2+MAND_MATH_STRIDE
   lda MAND_R1+2*MAND_MATH_STRIDE
   sta MAND_R2+2*MAND_MATH_STRIDE
   lda MAND_R1+3*MAND_MATH_STRIDE
   sta MAND_R2+3*MAND_MATH_STRIDE
   MAND_CALL API_FN_MUL    ; REG1 = X^2
   MAND_ST1 mand_x2
   MAND_LD MAND_R1, mand_y
   MAND_LD MAND_R2, mand_y
   MAND_CALL API_FN_MUL    ; REG1 = Y^2
   MAND_ST1 mand_y2
   MAND_LD MAND_R2, mand_x2
   MAND_CALL API_FN_ADD    ; REG1 = X^2+Y^2, never negative

   lda #<MAND_ESCAPE_F32   ; escape if REG1 > MAND_ESCAPE_F32 as integers
   cmp MAND_R1
   lda #>MAND_ESCAPE_F32
   sbc MAND_R1+MAND_MATH_STRIDE
   lda #^MAND_ESCAPE_F32
   sbc MAND_R1+2*MAND_MATH_STRIDE
   lda #(MAND_ESCAPE_F32 >> 24)
   sbc MAND_R1+3*MAND_MATH_STRIDE
   bcs next                ; no borrow: X^2+Y^2 <= 4
   jmp dec_i
next:

   MAND_LD MAND_R1, mand_x
   MAND_LD MAND_R2, mand_y
   MAND_CALL API_FN_MUL    ; REG1 = X*Y
   lda MAND_R1+2*MAND_MATH_STRIDE ; double it: add 1 to the exponent,
   asl                     ; which is bits 0-6 of byte 3 and bit 7 of
   lda MAND_R1+3*MAND_MATH_STRIDE ; byte 2, unless it is 0 (X*Y = 0)
   rol
   beq doubled
   lda MAND_R1+2*MAND_MATH_STRIDE
   eor #$80
   sta MAND_R1+2*MAND_MATH_STRIDE
   bmi doubled            ; bit 7 was clear: no carry
   inc MAND_R1+3*MAND_MATH_STRIDE
doubled:                  ; REG1 = 2*X*Y
   MAND_LD MAND_R2, mand_y0
   MAND_CALL API_FN_ADD    ; REG1 = 2*X*Y + Y0
   MAND_ST1 mand_y         ; Y = REG1
   MAND_LD MAND_R1, mand_x2
   MAND_LD MAND_R2, mand_y2
   MAND_CALL API_FN_SUB    ; REG1 = X^2 - Y^2
   MAND_LD MAND_R2, mand_x0
   MAND_CALL API_FN_ADD    ; REG1 = X^2 - Y^2 + X0
   MAND_ST1 mand_x         ; X = REG1
   inx
   cpx #MAND_MAX_IT
   beq dec_i
   jmp loop
dec_i:
   dex
   txa
   ply
   plx
   rts
.endproc
