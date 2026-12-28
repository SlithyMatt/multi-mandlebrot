; Mandelbrot iteration for the Neo6502, using the kernel Math API for
; floating point instead of 8.8 fixed point. A drop-in alternative to
; ../6502/mandelbrot.asm: mand_get has the same interface.
;
; The Math API does its arithmetic in the RP2040 firmware on 32-bit
; IEEE-754 floats (C "float"), the same precision as cc65's double.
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
MAND_LIMIT_F32 = $40800000 ; 4.0, escape limit for x^2+y^2

.ifndef MAND_WIDTH
MAND_WIDTH = 32
.endif
.ifndef MAND_HEIGHT
MAND_HEIGHT = 22
.endif
.ifndef MAND_MAX_IT
MAND_MAX_IT = 15
.endif

; Math API register block: type bytes of REG1/REG2 at +0/+1, then
; value byte n of REG1/REG2 at +n*stride / +n*stride+1 (n = 1 to 4)
MAND_MATH_STRIDE = 2
mand_regs:     .res 4*MAND_MATH_STRIDE+2

mand_xmin:     .dword MAND_XMIN_F32
mand_xmax:     .dword MAND_XMAX_F32
mand_ymin:     .dword MAND_YMIN_F32
mand_ymax:     .dword MAND_YMAX_F32
mand_limit:    .dword MAND_LIMIT_F32

mand_x0:       .dword 0
mand_y0:       .dword 0
mand_x:        .dword 0
mand_y:        .dword 0
mand_x2:       .dword 0
mand_y2:       .dword 0
mand_xtemp:    .dword 0
mand_px:       .byte 0
mand_py:       .byte 0

.macro MAND_LDF1 addr   ; REG1 = float at addr
   MATH_API_SET_REG1_FLOAT
   MATH_API_LOAD_REG1_DWORD addr
.endmacro

.macro MAND_LDF2 addr   ; REG2 = float at addr
   MATH_API_SET_REG2_FLOAT
   MATH_API_LOAD_REG2_DWORD addr
.endmacro

.macro MAND_LDI2 value  ; REG2 = integer constant
   MATH_API_SET_REG2_INT
   MATH_API_SET_REG2 value
.endmacro

.macro MAND_STF1 addr   ; float at addr = REG1
   MATH_API_STORE_REG1_DWORD addr
.endmacro

mand_get:   ; Input:
            ;  X,Y - bitmap coordinates
            ; Output: A - # iterations executed (0 to MAND_MAX_IT-1)
   phx
   phy
   stx mand_px
   sty mand_py
   ; The console API shares API_PARAMETERS, so point the Math API at the
   ; register block on every call
   MATH_API_SETUP_ZP mand_regs, MAND_MATH_STRIDE
   MATH_API_SET_PARAMS

   MATH_API_SET_REG1_INT
   MATH_API_LOAD_REG1_INT8 mand_px  ; REG1 = X coordinate
   MAND_LDF2 mand_xmax
   N6_MUL                  ; REG1 = X*Xmax
   MAND_LDI2 MAND_WIDTH
   N6_DIV                  ; REG1 = X*Xmax/width
   MAND_LDF2 mand_xmin
   N6_ADD                  ; REG1 = scaled X
   MAND_STF1 mand_x0       ; x0 = REG1

   MATH_API_SET_REG1_INT
   MATH_API_LOAD_REG1_INT8 mand_py  ; REG1 = Y coordinate
   MAND_LDF2 mand_ymax
   N6_MUL                  ; REG1 = Y*Ymax
   MAND_LDI2 MAND_HEIGHT
   N6_DIV                  ; REG1 = Y*Ymax/height
   MAND_LDF2 mand_ymin
   N6_ADD                  ; REG1 = scaled Y
   MAND_STF1 mand_y0       ; y0 = REG1

   ldx #3                  ; X = Y = 0.0 (all bits clear)
@clear:
   stz mand_x,x
   stz mand_y,x
   dex
   bpl @clear

   ldx #0                  ; X = I (init to 0)
@loop:
   MAND_LDF1 mand_x
   MAND_LDF2 mand_x
   N6_MUL                  ; REG1 = X^2
   MAND_STF1 mand_x2
   MAND_LDF1 mand_y
   MAND_LDF2 mand_y
   N6_MUL                  ; REG1 = Y^2
   MAND_STF1 mand_y2
   MAND_LDF2 mand_x2
   N6_ADD                  ; REG1 = X^2+Y^2
   MAND_LDF2 mand_limit
   N6_CMP                  ; A = $01 if X^2+Y^2 > 4
   cmp #1
   bne @do_it
   jmp @dec_i
@do_it:
   MATH_API_SET_PARAMS     ; compare result overwrote API_PARAMETERS+0
   MAND_LDF1 mand_x2
   MAND_LDF2 mand_y2
   N6_SUB                  ; REG1 = X^2 - Y^2
   MAND_LDF2 mand_x0
   N6_ADD                  ; REG1 = X^2 - Y^2 + X0
   MAND_STF1 mand_xtemp    ; Xtemp = REG1
   MAND_LDF1 mand_x
   MAND_LDI2 2
   N6_MUL                  ; REG1 = 2*X
   MAND_LDF2 mand_y
   N6_MUL                  ; REG1 = 2*X*Y
   MAND_LDF2 mand_y0
   N6_ADD                  ; REG1 = 2*X*Y + Y0
   MAND_STF1 mand_y        ; Y = REG1
   ldy #3
@copy:
   lda mand_xtemp,y
   sta mand_x,y            ; X = Xtemp
   dey
   bpl @copy
   inx
   cpx #MAND_MAX_IT
   beq @dec_i
   jmp @loop
@dec_i:
   dex
   txa
   ply
   plx
   rts
