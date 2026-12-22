#ifndef GENESIS_GPU_H
#define GENESIS_GPU_H

#include <stdint.h>

enum { WIDTH = 320, HEIGHT = 240 };
enum { WORLD = 1, TERMINAL = 2, OVERLAY = 3, SKY = 4, POINTER = 8 };
enum gravity { DOWN, LEFT, UP, RIGHT };
enum { RAIN = 4, SOW = 8, GROW = 16, FROZEN = 32, STORM = 64, PAINT = 128 };

void gpu_wait(void);
void gpu_palette(uint8_t index, uint16_t rgb);
void gpu_fill_rect(unsigned x, unsigned y, unsigned w, unsigned h, uint8_t color);
void gpu_rect(unsigned x, unsigned y, unsigned w, unsigned h, uint8_t color);
void gpu_line(unsigned x, unsigned y, unsigned x1, unsigned y1, uint8_t color);
void gpu_glyph(unsigned x, unsigned y, char ch, uint8_t color, unsigned zoom);
void gpu_text(unsigned x, unsigned y, const char *s, uint8_t color, unsigned zoom);
void gpu_present(unsigned layers);
void gpu_step(enum gravity direction, unsigned effects);
void gpu_pointer(unsigned x, unsigned y);
void gpu_environment(unsigned x, unsigned y, unsigned season, unsigned density,
                     unsigned motion, unsigned stars, unsigned moon, unsigned weather);

static inline void gpu_clear(uint8_t color) {
    gpu_fill_rect(0, 0, WIDTH, HEIGHT, color);
}

static inline void gpu_pixel(unsigned x, unsigned y, uint8_t color) {
    gpu_fill_rect(x, y, 1, 1, color);
}

#endif
