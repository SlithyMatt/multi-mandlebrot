/*
 * Mandelbrot plot for the Neo6502, in C (cc65): 32x22 character
 * cells, 15 iterations, floating point done by the kernel Math API.
 * An optimized version of neo6502-mandelbrot_float.c.
 *
 * cc65 has no floating point type, so values are held as the raw bits
 * of a 32-bit IEEE-754 float in an n6float (uint32_t), and all the
 * arithmetic is done by the Neo6502 firmware.
 *
 * Passing 32-bit values to functions is slow in cc65, as they go on its
 * software stack, so the values are globals, and the N6_ macros copy
 * them byte by byte between the globals and the Math API registers, at
 * fixed addresses. A result stays in REG1 for the next operation.
 *
 * The time taken is printed below the plot.
 *
 * Build: cl65 -t neo6502 -O -o mancfo.neo neo6502-mandelbrot_float_opt.c
 */

#include <conio.h>
#include <time.h>
#include <stdint.h>
#include <neo6502.h>

typedef uint32_t n6float;   /* bits of a 32-bit IEEE-754 float */

#define MAND_WIDTH  32
#define MAND_HEIGHT 22
#define MAND_MAX_IT 15

static const n6float mand_xmin  = 0xC0200000UL;  /* -2.5 */
static const n6float mand_xmax  = 0x40600000UL;  /*  3.5 */
static const n6float mand_ymin  = 0xBF800000UL;  /* -1.0 */
static const n6float mand_ymax  = 0x40000000UL;  /*  2.0 */
static const n6float mand_limit = 0x40800000UL;  /*  4.0 */

/*
 * Neo6502 Math API (group 4)
 */

#define NEO_MATH_ADD        0x00
#define NEO_MATH_SUB        0x01
#define NEO_MATH_MUL        0x02
#define NEO_MATH_DIV_DEC    0x03
#define NEO_MATH_COMP       0x06

#define N6_TYPE_INT     0x00
#define N6_TYPE_FLOAT   0x40

/* Register block: the type bytes of REG1 and REG2 are at +0 and +1, and
** value byte n (n = 0 to 3) of each is N6_STRIDE*(n+1) bytes after its
** type byte. */
#define N6_STRIDE   2
static unsigned char n6_regs[2 + 4 * N6_STRIDE];

#define N6_REG1_TYPE        n6_regs[0]
#define N6_REG2_TYPE        n6_regs[1]
#define N6_REG1_BYTE(n)     n6_regs[N6_STRIDE * ((n) + 1)]
#define N6_REG2_BYTE(n)     n6_regs[N6_STRIDE * ((n) + 1) + 1]

/* Byte n of an n6float variable */
#define N6_BYTE(v, n)       (((unsigned char *)&(v))[n])

/* REG1 or REG2 = a float variable */
#define N6_LOAD1(v) do {                                \
    N6_REG1_TYPE    = N6_TYPE_FLOAT;                    \
    N6_REG1_BYTE(0) = N6_BYTE(v, 0);                    \
    N6_REG1_BYTE(1) = N6_BYTE(v, 1);                    \
    N6_REG1_BYTE(2) = N6_BYTE(v, 2);                    \
    N6_REG1_BYTE(3) = N6_BYTE(v, 3);                    \
} while (0)

#define N6_LOAD2(v) do {                                \
    N6_REG2_TYPE    = N6_TYPE_FLOAT;                    \
    N6_REG2_BYTE(0) = N6_BYTE(v, 0);                    \
    N6_REG2_BYTE(1) = N6_BYTE(v, 1);                    \
    N6_REG2_BYTE(2) = N6_BYTE(v, 2);                    \
    N6_REG2_BYTE(3) = N6_BYTE(v, 3);                    \
} while (0)

/* REG1 or REG2 = an integer from 0 to 255. An operation on an integer
** and a float gives a float. */
#define N6_LOAD1_U8(b) do {                             \
    N6_REG1_TYPE    = N6_TYPE_INT;                      \
    N6_REG1_BYTE(0) = (b);                              \
    N6_REG1_BYTE(1) = 0;                                \
    N6_REG1_BYTE(2) = 0;                                \
    N6_REG1_BYTE(3) = 0;                                \
} while (0)

#define N6_LOAD2_U8(b) do {                             \
    N6_REG2_TYPE    = N6_TYPE_INT;                      \
    N6_REG2_BYTE(0) = (b);                              \
    N6_REG2_BYTE(1) = 0;                                \
    N6_REG2_BYTE(2) = 0;                                \
    N6_REG2_BYTE(3) = 0;                                \
} while (0)

/* A float variable = REG1 */
#define N6_STORE1(v) do {                               \
    N6_BYTE(v, 0) = N6_REG1_BYTE(0);                    \
    N6_BYTE(v, 1) = N6_REG1_BYTE(1);                    \
    N6_BYTE(v, 2) = N6_REG1_BYTE(2);                    \
    N6_BYTE(v, 3) = N6_REG1_BYTE(3);                    \
} while (0)

/* Call a Math API function on REG1 and REG2. The parameters are set
** every time, as other API calls and N6_CMP change them. */
#define N6_CALL(func) do {                              \
    NEO_WAIT();                                         \
    NEO.param[0] = (unsigned)n6_regs & 0xFF;            \
    NEO.param[1] = (unsigned)n6_regs >> 8;              \
    NEO.param[2] = N6_STRIDE;                           \
    NEO_CALL(NEO_GROUP_MATH, (func));                   \
    NEO_WAIT();                                         \
} while (0)

#define N6_ADD()    N6_CALL(NEO_MATH_ADD)       /* REG1 = REG1 + REG2 */
#define N6_SUB()    N6_CALL(NEO_MATH_SUB)       /* REG1 = REG1 - REG2 */
#define N6_MUL()    N6_CALL(NEO_MATH_MUL)       /* REG1 = REG1 * REG2 */
#define N6_DIV()    N6_CALL(NEO_MATH_DIV_DEC)   /* REG1 = REG1 / REG2 */
#define N6_CMP()    N6_CALL(NEO_MATH_COMP)      /* sets N6_CMP_RESULT */

/* After N6_CMP: $FF if REG1 < REG2, 0 if equal, 1 if REG1 > REG2 */
#define N6_CMP_RESULT   (NEO.param[0])
#define N6_GREATER      0x01

/*
 * The plot
 */

static n6float x0, y0, x, y, x2, y2;
static unsigned char px, py, i;

/* Returns the number of iterations executed (0 to MAND_MAX_IT-1) for
** cell (px, py) */
static unsigned char mand_get(void)
{
    N6_LOAD1_U8(px);            /* x0 = px * xmax / width + xmin */
    N6_LOAD2(mand_xmax);
    N6_MUL();
    N6_LOAD2_U8(MAND_WIDTH);
    N6_DIV();
    N6_LOAD2(mand_xmin);
    N6_ADD();
    N6_STORE1(x0);

    N6_LOAD1_U8(py);            /* y0 = py * ymax / height + ymin */
    N6_LOAD2(mand_ymax);
    N6_MUL();
    N6_LOAD2_U8(MAND_HEIGHT);
    N6_DIV();
    N6_LOAD2(mand_ymin);
    N6_ADD();
    N6_STORE1(y0);

    x = 0;                      /* 0.0 is all bits clear */
    y = 0;
    for (i = 0; i < MAND_MAX_IT; ++i) {
        N6_LOAD1(x);            /* x2 = x * x */
        N6_LOAD2(x);
        N6_MUL();
        N6_STORE1(x2);
        N6_LOAD1(y);            /* y2 = y * y */
        N6_LOAD2(y);
        N6_MUL();
        N6_STORE1(y2);
        N6_LOAD2(x2);           /* if (y2 + x2 > 4) break */
        N6_ADD();
        N6_LOAD2(mand_limit);
        N6_CMP();
        if (N6_CMP_RESULT == N6_GREATER) {
            break;
        }
        N6_LOAD1(x);            /* y = x * 2 * y + y0, from the old x */
        N6_LOAD2_U8(2);
        N6_MUL();
        N6_LOAD2(y);
        N6_MUL();
        N6_LOAD2(y0);
        N6_ADD();
        N6_STORE1(y);
        N6_LOAD1(x2);           /* x = x2 - y2 + x0 */
        N6_LOAD2(y2);
        N6_SUB();
        N6_LOAD2(x0);
        N6_ADD();
        N6_STORE1(x);
    }
    return i - 1;
}

int main(void)
{
    clock_t start, ticks;

    start = clock();
    clrscr();
    textcolor(COLOR_WHITE);
    for (py = 0; py < MAND_HEIGHT; ++py) {
        gotoxy(0, py);
        for (px = 0; px < MAND_WIDTH; ++px) {
            bgcolor(mand_get());
            cputc(' ');
        }
    }
    ticks = clock() - start;
    bgcolor(COLOR_BLACK);
    gotoxy(0, MAND_HEIGHT);
    cprintf("Time = %lu.%02u seconds", ticks / CLOCKS_PER_SEC,
            (unsigned)(ticks % CLOCKS_PER_SEC));

    /* Wait for a key, since returning to BASIC clears the screen */
    cgetc();
    return 0;
}
