#include "board.h"
#include "gpu.h"

enum { FILL = 1, LINE, GLYPH, PRESENT, STEP, POINTER_POS, ENVIRONMENT };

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

void gpu_glyph(unsigned x, unsigned y, char ch, uint8_t color, unsigned zoom) {
    if (x >= WIDTH || y >= HEIGHT) return;
    gpu_wait();
    GPU_POS = pair(x, y);
    GPU_COMMAND = GLYPH | color << 8 | (uint8_t)ch << 16 | ((zoom & 3u) << 24);
}

void gpu_text(unsigned x, unsigned y, const char *s, uint8_t color, unsigned zoom) {
    while (*s && x < WIDTH) {
        gpu_glyph(x, y, *s++, color, zoom);
        x += (9u << zoom);
    }
}

void gpu_present(unsigned layers) {
    gpu_wait();
    GPU_COMMAND = PRESENT | layers << 8;
    gpu_wait(); // The old front bank is writable only after the flip.
}

void gpu_step(enum gravity direction, unsigned effects) {
    gpu_wait();
    GPU_COMMAND = STEP | (direction | effects) << 8;
}

void gpu_pointer(unsigned x, unsigned y) {
    gpu_wait();
    GPU_POS = pair(x, y);
    GPU_COMMAND = POINTER_POS;
}

void gpu_environment(unsigned x, unsigned y, unsigned season, unsigned density,
                     unsigned motion, unsigned stars, unsigned moon, unsigned weather) {
    gpu_wait();
    GPU_ARG = pair(x,y);
    GPU_COMMAND = ENVIRONMENT | season << 8 | density << 10 | (motion & 2047) << 12 |
                  stars << 23 | moon << 25 | weather << 26;
}
