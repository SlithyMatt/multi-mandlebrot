#include <stdio.h>
#include <stdint.h>
#include <misterocket/sdk.h>
#include <misterocket/io.h>

/* The text font is 1 bpp, 8 bytes a glyph, for characters $20-$7E at VRAM
   TEXT_FONT. The plot replaces BLOCK's glyph with a solid square, so each
   pixel is that character in the color of its iteration count. */
#define TEXT_FONT 0x1EC00
#define BLOCK '#'
#define TEXT_WHITE 15

/* Text color n is palette entry n * 16 + 1; one color per iteration count,
   blue through green and yellow to red, with the set itself black */
static const uint8_t colors[15][3] = {
    {  0,   0,  64}, {  0,   0, 128}, {  0,   0, 192}, {  0,  64, 255},
    {  0, 128, 255}, {  0, 192, 255}, {  0, 255, 255}, {  0, 255, 128},
    {  0, 255,   0}, {128, 255,   0}, {255, 255,   0}, {255, 192,   0},
    {255, 128,   0}, {255,   0,   0}, {  0,   0,   0},
};

static void setup_screen(void) {
    text_init();
    vram_fill_at(TEXT_FONT + (BLOCK - 0x20) * 8, 8, 0xFF);
    dma_wait();
    for (uint8_t c = 0; c < 15; c++) {
        pal_set(c * 16 + 1, colors[c]);
    }
}

/* Vertical blanks since the program started, about 60 per second */
static uint16_t read_frames(void) {
    uint16_t frames = MR_IO8(FRAME_L);    /* latches FRAME_H */
    return frames | (uint16_t)MR_IO8(FRAME_H) << 8;
}

int main() {
    setup_screen();
    uint16_t start = read_frames();
    for (int py = 0; py < 22; py++) {
        for (int px = 0; px < 32; px++) {
            float xz = (float)px*3.5f/32.0f-2.5f;
            float yz = (float)py*2.0f/22.0f-1.0f;
            float x = 0;
            float y = 0;
            int i;
            for (i = 0; i < 15; i++) {
                if (x*x+y*y > 4.0f) {
                    break;
                }
                float xt = x*x - y*y + xz;
                y = 2.0f*x*y + yz;
                x = xt;
            }
            text_set_color(i-1);
            printf("%c", BLOCK);
        }
        printf("\n");
    }
    uint16_t delta = read_frames() - start;
    float seconds = (float)delta / 60.0f;
    text_set_color(TEXT_WHITE);
    printf("Time = %f seconds\n", printf_float(seconds));

}

