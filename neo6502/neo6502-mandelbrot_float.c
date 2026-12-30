/*
 * Mandelbrot plot for the Neo6502, in C (cc65): 32x22 character
 * cells, 15 iterations, floating point done by the kernel Math API.
 *
 * cc65 has no floating point type, so values are held as the raw bits
 * of a 32-bit IEEE-754 float in an n6float (uint32_t), and all the
 * arithmetic is done by the Neo6502 firmware through the n6f_ functions.
 *
 * The time taken is printed below the plot.
 *
 * Build: cl65 -t neo6502 -O -o mancf.neo neo6502-mandelbrot_float.c
 */

#include <conio.h>
#include <time.h>
#include <stdint.h>
#include <neo6502.h>

typedef uint32_t n6float;   /* bits of a 32-bit IEEE-754 float */

#define MAND_XMIN   0xC0200000UL  /* -2.5 */
#define MAND_XMAX   0x40600000UL  /*  3.5 */
#define MAND_YMIN   0xBF800000UL  /* -1.0 */
#define MAND_YMAX   0x40000000UL  /*  2.0 */
#define MAND_LIMIT  0x40800000UL  /*  4.0 */
#define N6F_ZERO    0x00000000UL  /*  0.0 */
#define N6F_TWO     0x40000000UL  /*  2.0 */

#define MAND_WIDTH  32
#define MAND_HEIGHT 22
#define MAND_MAX_IT 15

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

#define N6_REG1     0
#define N6_REG2     1

/* Register block: the type bytes of REG1 and REG2 are at +0 and +1, and
** value byte n (n = 0 to 3) of each is N6_STRIDE*(n+1) bytes after its
** type byte. */
#define N6_STRIDE   2
static unsigned char n6_regs[2 + 4 * N6_STRIDE];

static void n6_set(unsigned char reg, unsigned char type, n6float v)
{
    const unsigned char *b = (const unsigned char *)&v;
    unsigned char *r = n6_regs + reg;

    r[0]             = type;
    r[N6_STRIDE * 1] = b[0];
    r[N6_STRIDE * 2] = b[1];
    r[N6_STRIDE * 3] = b[2];
    r[N6_STRIDE * 4] = b[3];
}

static n6float n6_get_reg1(void)
{
    n6float v;
    unsigned char *b = (unsigned char *)&v;

    b[0] = n6_regs[N6_STRIDE * 1];
    b[1] = n6_regs[N6_STRIDE * 2];
    b[2] = n6_regs[N6_STRIDE * 3];
    b[3] = n6_regs[N6_STRIDE * 4];
    return v;
}

static void n6_call(unsigned char func)
{
    NEO_WAIT();
    NEO.param[0] = (unsigned)n6_regs & 0xFF;
    NEO.param[1] = (unsigned)n6_regs >> 8;
    NEO.param[2] = N6_STRIDE;
    NEO_CALL(NEO_GROUP_MATH, func);
    NEO_WAIT();
}

static n6float n6f_op(unsigned char func, n6float a, n6float b)
{
    n6_set(N6_REG1, N6_TYPE_FLOAT, a);
    n6_set(N6_REG2, N6_TYPE_FLOAT, b);
    n6_call(func);
    return n6_get_reg1();
}

static n6float n6f_add(n6float a, n6float b)
{
    return n6f_op(NEO_MATH_ADD, a, b);
}

static n6float n6f_sub(n6float a, n6float b)
{
    return n6f_op(NEO_MATH_SUB, a, b);
}

static n6float n6f_mul(n6float a, n6float b)
{
    return n6f_op(NEO_MATH_MUL, a, b);
}

static n6float n6f_div(n6float a, n6float b)
{
    return n6f_op(NEO_MATH_DIV_DEC, a, b);
}

/* Returns -1 if a < b, 0 if a == b, 1 if a > b */
static signed char n6f_cmp(n6float a, n6float b)
{
    n6_set(N6_REG1, N6_TYPE_FLOAT, a);
    n6_set(N6_REG2, N6_TYPE_FLOAT, b);
    n6_call(NEO_MATH_COMP);
    return (signed char)NEO.param[0];
}

/* The API has no int-to-float call, but a binary operation on an int and
** a float gives a float, so add the int to 0.0 */
static n6float n6f_from_int(int i)
{
    n6_set(N6_REG1, N6_TYPE_INT, (n6float)(int32_t)i);
    n6_set(N6_REG2, N6_TYPE_FLOAT, N6F_ZERO);
    n6_call(NEO_MATH_ADD);
    return n6_get_reg1();
}

/* Returns the number of iterations executed (0 to MAND_MAX_IT-1) */
static unsigned char mand_get(unsigned char px, unsigned char py)
{
    n6float x0, y0, x, y, x2, y2, xtemp;
    unsigned char i;

    x0 = n6f_add(n6f_div(n6f_mul(n6f_from_int(px), MAND_XMAX),
                         n6f_from_int(MAND_WIDTH)),
                 MAND_XMIN);
    y0 = n6f_add(n6f_div(n6f_mul(n6f_from_int(py), MAND_YMAX),
                         n6f_from_int(MAND_HEIGHT)),
                 MAND_YMIN);

    x = N6F_ZERO;
    y = N6F_ZERO;
    for (i = 0; i < MAND_MAX_IT; ++i) {
        x2 = n6f_mul(x, x);
        y2 = n6f_mul(y, y);
        if (n6f_cmp(n6f_add(x2, y2), MAND_LIMIT) > 0) {
            break;
        }
        xtemp = n6f_add(n6f_sub(x2, y2), x0);
        y = n6f_add(n6f_mul(n6f_mul(x, N6F_TWO), y), y0);
        x = xtemp;
    }
    return i - 1;
}

int main(void)
{
    unsigned char px, py;
    clock_t start, ticks;

    start = clock();
    clrscr();
    textcolor(COLOR_WHITE);
    for (py = 0; py < MAND_HEIGHT; ++py) {
        gotoxy(0, py);
        for (px = 0; px < MAND_WIDTH; ++px) {
            bgcolor(mand_get(px, py));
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
