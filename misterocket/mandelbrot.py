# Mandelbrot plot for MiSTeRocket, in MicroPython: 32x22 cells, 15 iterations,
# single-precision float. It draws the same plot as mandelbrot.c, with each cell
# a solid square colored by its iteration count, and prints the time taken.
#
# Run it from the data disk with execfile("mandelbrot.py") or import mandelbrot.

import time
import misterocket as m

# The text font is 1 bpp, 8 bytes a glyph, for characters $20-$7E at VRAM
# TEXT_FONT. The plot replaces BLOCK's glyph with a solid square, so each
# cell is that character in the color of its iteration count.
TEXT_FONT = 0x1EC00
BLOCK = "#"

# Text color n is palette entry n * 16 + 1; one color per iteration count,
# blue through green and yellow to red, with the set itself black
COLORS = (
    (0, 0, 64), (0, 0, 128), (0, 0, 192), (0, 64, 255),
    (0, 128, 255), (0, 192, 255), (0, 255, 255), (0, 255, 128),
    (0, 255, 0), (128, 255, 0), (255, 255, 0), (255, 192, 0),
    (255, 128, 0), (255, 0, 0), (0, 0, 0),
)


def setup_screen():
    m.cls()
    m.vram_fill(TEXT_FONT + (ord(BLOCK) - 0x20) * 8, 8, 0xFF)
    for c in range(15):
        m.palette(c * 16 + 1, bytes(COLORS[c]))


def plot():
    # Returns the time taken in ms. time.ticks_ms() wraps every 8.192 s here,
    # as small ints are 14 bits, so add up the time four times a row.
    text = m.text
    ticks_ms = time.ticks_ms
    elapsed = 0
    last = ticks_ms()
    for py in range(22):
        for px in range(32):
            xz = px * 3.5 / 32 - 2.5
            yz = py * 2.0 / 22 - 1.0
            x = 0.0
            y = 0.0
            for i in range(15):
                if x * x + y * y > 4.0:
                    break
                xt = x * x - y * y + xz
                y = 2.0 * x * y + yz
                x = xt
            else:
                i = 15
            text(px, py, BLOCK, i - 1)
            if px & 7 == 7:
                now = ticks_ms()
                elapsed += time.ticks_diff(now, last)
                last = now
    return elapsed


setup_screen()
seconds = plot() / 1000
# The cursor is still at the top: move it below the plot
print("\n" * 22 + "Time = %.2f seconds" % seconds)
