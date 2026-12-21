#include "board.h"
#include "gpu.h"

enum { FILL = 1, LINE, GLYPH, PRESENT, STEP };

void gpu_wait(void) {
    while (GPU_COMMAND & 1u) {}
}

void gpu_palette(uint8_t index, uint16_t rgb) {
    gpu_wait();
    GPU_PALETTE = (unsigned)index << 16 | (rgb & 0xfff);
}

static unsigned pair(unsigned x, unsigned y) {
    return y << 16 | x;
}

void gpu_fill_rect(unsigned x, unsigned y, unsigned w, unsigned h, uint8_t color) {
    if (x >= WIDTH || y >= HEIGHT || !w || !h) return;
    gpu_wait();
    GPU_POS = pair(x, y);
    GPU_ARG = pair(w > WIDTH ? WIDTH : w, h > HEIGHT ? HEIGHT : h);
    GPU_COMMAND = FILL | color << 8;
}

void gpu_rect(unsigned x, unsigned y, unsigned w, unsigned h, uint8_t color) {
    if (x >= WIDTH || y >= HEIGHT || !w || !h) return;
    gpu_fill_rect(x, y, w, 1, color);
    gpu_fill_rect(x, y, 1, h, color);
    if (h <= HEIGHT - y) gpu_fill_rect(x, y + h - 1, w, 1, color);
    if (w <= WIDTH - x) gpu_fill_rect(x + w - 1, y, 1, h, color);
}

void gpu_line(unsigned x, unsigned y, unsigned x1, unsigned y1, uint8_t color) {
    if ((x | y | x1 | y1) > 1023) return;
    gpu_wait();
    GPU_POS = pair(x, y);
    GPU_ARG = pair(x1, y1);
    GPU_COMMAND = LINE | color << 8;
}

void gpu_glyph(unsigned x, unsigned y, char ch, uint8_t color, int double_size) {
    if (x >= WIDTH || y >= HEIGHT) return;
    gpu_wait();
    GPU_POS = pair(x, y);
    GPU_COMMAND = GLYPH | color << 8 | (uint8_t)ch << 16 | (!!double_size << 24);
}

void gpu_text(unsigned x, unsigned y, const char *s, uint8_t color, int double_size) {
    while (*s && x < WIDTH) {
        gpu_glyph(x, y, *s++, color, double_size);
        x += double_size ? 18 : 9;
    }
}

void gpu_present(unsigned layers) {
    gpu_wait();
    GPU_COMMAND = PRESENT | layers << 8;
    gpu_wait(); // The old front bank is writable only after the flip.
}

void gpu_step(enum gravity direction) {
    gpu_wait();
    GPU_COMMAND = STEP | direction << 8;
}
