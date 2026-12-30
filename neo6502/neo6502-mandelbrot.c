/*
 * Baseline Mandelbrot plot for the Neo6502, in C (cc65): 32x22 character
 * cells, 15 iterations, 8.8 fixed point. It matches neo6502-mandelbrot.asm
 * (and the shared 6502 fixed point code) cell for cell. Each cell is a space
 * with the iteration count as its background colour.
 *
 * The time taken is printed below the plot.
 *
 * Build: cl65 -t neo6502 -O -o manc.neo neo6502-mandelbrot.c
 */

#include <conio.h>
#include <time.h>

#define MAND_XMIN   0xFD80  /* -2.5 */
#define MAND_XMAX   0x0380  /*  3.5 */
#define MAND_YMIN   0xFF00  /* -1   */
#define MAND_YMAX   0x0200  /*  2   */

#define MAND_WIDTH  32
#define MAND_HEIGHT 22
#define MAND_MAX_IT 15

typedef int fixed;  /* 8.8 signed fixed point */

/* Multiply and divide on the magnitudes and then apply the sign, as the
   shared 6502 code does, so results truncate toward zero the same way. */

static fixed fp_multiply(fixed a, fixed b)
{
    unsigned long r;
    unsigned char negative = 0;

    if (a < 0) { a = -a; negative = 1; }
    if (b < 0) { b = -b; negative ^= 1; }
    r = ((unsigned long)(unsigned)a * (unsigned)b) >> 8;
    return negative ? -(fixed)r : (fixed)r;
}

static fixed fp_divide(fixed a, fixed b)
{
    unsigned long r;
    unsigned char negative = 0;

    if (a < 0) { a = -a; negative = 1; }
    if (b < 0) { b = -b; negative ^= 1; }
    r = ((unsigned long)(unsigned)a << 8) / (unsigned)b;
    return negative ? -(fixed)r : (fixed)r;
}

/* Returns the number of iterations executed (0 to MAND_MAX_IT-1) */
static unsigned char mand_get(unsigned char px, unsigned char py)
{
    fixed x0, y0, x, y, x2, y2, xtemp;
    unsigned char i;

    x0 = fp_divide(fp_multiply(px << 8, MAND_XMAX), MAND_WIDTH << 8)
         + (fixed)MAND_XMIN;
    y0 = fp_divide(fp_multiply(py << 8, MAND_YMAX), MAND_HEIGHT << 8)
         + (fixed)MAND_YMIN;

    x = 0;
    y = 0;
    for (i = 0; i < MAND_MAX_IT; ++i) {
        x2 = fp_multiply(x, x);
        y2 = fp_multiply(y, y);
        if (x2 + y2 > (4 << 8)) {
            break;
        }
        xtemp = x2 - y2 + x0;
        y = fp_multiply(x << 1, y) + y0;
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
