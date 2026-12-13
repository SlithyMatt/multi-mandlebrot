; Baseline Mandelbrot plot for MiSTeRocket: 32x22 character cells,
; 15 iterations, 8.8 fixed point. Each cell is a solid square in the color
; of its iteration count, as in mandelbrot.c.
;
; Build with build.sh, or:
;   r88asm -I <misterocket>/sdk -o mandasm.R88 mandelbrot.asm

.include "sdk.inc"

MAND_WIDTH  = 32
MAND_HEIGHT = 22
MAND_MAX_IT = 15
MAND_XMIN   = $FD80             ; -2.5
MAND_XSTEP  = $001C             ; 3.5 / 32 = 0.109375, exact in 8.8
MAND_YSPAN  = $0200             ; 2.0: y0 = py * 2.0 / 22 - 1.0
MAND_LIMIT  = $04               ; escape when x^2 + y^2 > 4.0

FRAMES_PER_SEC = 60

; The text font is 1 bpp, 8 bytes a glyph, for characters $20-$7E. BLOCK's
; glyph is replaced with a solid square, so each cell is that character in
; the color of its iteration count: text color n is palette entry n * 16 + 1.
BLOCK       = '#'
TEXT_WHITE  = 15

main:
	jsr setup_screen
	lda FRAME_L                 ; latches FRAME_H
	sta start_frame
	lda FRAME_H
	sta start_frame+1

	SET8 py, 0
row:
	; y0 = py * 2.0 / 22 - 1.0
	lda py
	asl a                       ; py * $0200 = (py * 2) << 8
	ldb a
	ldc #0
	LDDD MAND_HEIGHT
	jsr div16
	dec b                       ; - 1.0
	STBC_M y0
	SET16 x0, MAND_XMIN
	SET8 px, 0
col:
	jsr mand_get                ; A = iterations - 1 (0 to MAND_MAX_IT-1)
	jsr text_set_color
	lda #BLOCK
	jsr text_putc
	ADD16 x0, MAND_XSTEP
	lda px
	inc a
	sta px
	cpa #MAND_WIDTH
	jpnz col
	lda #'\n'
	jsr text_putc
	lda py
	inc a
	sta py
	cpa #MAND_HEIGHT
	jpnz row

	jsr print_time
	rts

; ---------------------------------------------------------------------------
; mand_get: iterate the point (x0, y0)
; Output: A = iterations run before it escaped, less one (0 to MAND_MAX_IT-1)
; ---------------------------------------------------------------------------
mand_get:
	SET16 x, 0
	SET16 y, 0
	SET8 iter, 0
mand_loop:
	LDBC_M x                    ; x2 = x * x
	exd
	LDBC_M x
	jsr fmul
	STBC_M x2
	LDBC_M y                    ; y2 = y * y
	exd
	LDBC_M y
	jsr fmul
	STBC_M y2
	lda c                       ; BC = x2 + y2
	add x2
	ldc a
	lda b
	adc x2+1
	cpa #MAND_LIMIT             ; > 4.0: integer part over 4, or 4 and more
	jmpc mand_check
	jmp mand_iterate
mand_check:
	jpnz mand_done
	lda c
	cpaz
	jpnz mand_done
mand_iterate:
	lda x2                      ; xtemp = x2 - y2 + x0
	sub y2
	ldc a
	lda x2+1
	sbc y2+1
	ldb a
	lda c
	add x0
	sta xtemp
	lda b
	adc x0+1
	sta xtemp+1
	LDBC_M x                    ; y = 2 * x * y + y0
	exd
	LDBC_M y
	jsr fmul
	asl c
	rol b
	lda c
	add y0
	sta y
	lda b
	adc y0+1
	sta y+1
	MOV16 x, xtemp              ; x = xtemp
	lda iter
	inc a
	sta iter
	cpa #MAND_MAX_IT
	jmpz mand_done
	jmp mand_loop
mand_done:
	lda iter
	dec a
	rts

; ---------------------------------------------------------------------------
; fmul: BC = BC * DD, signed 8.8 fixed point, rounded toward zero
; Uses A, DD, EE, R0-R4 and fmul_sign, fmul_mid
; ---------------------------------------------------------------------------
fmul:
	lda b                       ; the product's sign is the operands' signs
	sta fmul_sign               ; exclusive-ored
	jmpp fmul_bc_pos
	jsr neg_bc
fmul_bc_pos:
	exd
	lda b
	xor fmul_sign
	sta fmul_sign
	lda b
	jmpp fmul_dd_pos
	jsr neg_bc
fmul_dd_pos:
	exd
	jsr mul16                   ; BC = bits 15-0, DD = bits 31-16
	stb fmul_mid                ; bits 15-8
	exd                         ; C = bits 23-16
	ldb c
	ldc fmul_mid                ; BC = bits 23-8
	lda fmul_sign
	jmpp fmul_done
	jmp neg_bc
fmul_done:
	rts

; neg_bc: BC = -BC
neg_bc:
	ldaz
	sub c
	ldc a
	ldaz
	sbc b
	ldb a
	rts

; ---------------------------------------------------------------------------
; setup_screen: the text layer, the solid glyph and the colors
; ---------------------------------------------------------------------------
setup_screen:
	jsr text_init
	LDBC (TEXT_FONT + (BLOCK - $20) * 8) & $FFFF
	LDDD 8
	LDEE $FF
	lda #(TEXT_FONT + (BLOCK - $20) * 8) >> 16
	jsr vram_fill
	jsr dma_wait
	SET8 color, 0
	LDBC colors
setup_loop:
	PUSHBC
	lda color                   ; palette entry color * 16 + 1
	asl a
	asl a
	asl a
	asl a
	inc a
	jsr pal_set
	PULLBC
	lda c                       ; next color's RGB
	add #3
	ldc a
	lda b
	adcz
	ldb a
	lda color
	inc a
	sta color
	cpa #MAND_MAX_IT
	jpnz setup_loop
	rts

; ---------------------------------------------------------------------------
; print_time: "Time = S.hh seconds", from the frame counter
; ---------------------------------------------------------------------------
print_time:
	lda FRAME_L                 ; BC = frames since start_frame
	ldc a
	lda FRAME_H
	ldb a
	lda c
	sub start_frame
	ldc a
	lda b
	sbc start_frame+1
	ldb a
	LDDD FRAMES_PER_SEC
	jsr div16                   ; BC = seconds, DD = frames left over
	PUSHDD
	PUSHBC
	lda #TEXT_WHITE
	jsr text_set_color
	LDBC time_text
	jsr text_print
	PULLBC
	jsr text_dec16
	lda #'.'
	jsr text_putc
	PULLBC                      ; hundredths = frames left * 100 / 60
	lda c
	ldc #100
	jsr mul8
	LDDD FRAMES_PER_SEC
	jsr div16
	lda c
	cpa #10
	jmpc print_two_digits
	PUSHBC
	lda #'0'
	jsr text_putc
	PULLBC
print_two_digits:
	lda c
	jsr text_dec8
	LDBC seconds_text
	jmp text_print

; ---------------------------------------------------------------------------
; Data
; ---------------------------------------------------------------------------
time_text:      .byte "Time = ", 0
seconds_text:   .byte " seconds\n", 0

; One color per iteration count, blue through green and yellow to red, with
; the set itself black
colors:
	.byte   0,   0,  64,    0,   0, 128,    0,   0, 192,    0,  64, 255
	.byte   0, 128, 255,    0, 192, 255,    0, 255, 255,    0, 255, 128
	.byte   0, 255,   0,  128, 255,   0,  255, 255,   0,  255, 192,   0
	.byte 255, 128,   0,  255,   0,   0,    0,   0,   0

.include "sdk.asm"

; Variables
.org SDK_RAM
start_frame:    .res 2
px:             .res 1
py:             .res 1
x0:             .res 2
y0:             .res 2
x:              .res 2
y:              .res 2
x2:             .res 2
y2:             .res 2
xtemp:          .res 2
iter:           .res 1
color:          .res 1
fmul_sign:      .res 1
fmul_mid:       .res 1
