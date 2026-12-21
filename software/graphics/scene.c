#include "board.h"
#include "gpu.h"
#include "scene.h"

// Dusk sky, lake, then silhouettes and highlights. Both scenes share the ink.
enum { FAR = 14, NEAR, SHORE, NIGHT, CORAL, GOLD, LIGHT };
static void colors(void) {
    static const uint16_t rgb[] = {
        0x236, 0x347, 0x558, 0x769, 0xa79, 0xd89, 0xfa8, 0xfc9,
        0xa89, 0x879, 0x669, 0x458, 0x347, 0x236,
        0x856, 0x536, 0x324, 0x112, 0xf97, 0xfd8, 0xffc
    };
    for (unsigned i = 0; i < sizeof rgb / sizeof rgb[0]; ++i)
        gpu_palette(i, rgb[i]);
}

// Heights sampled every 16 columns. Interpolate in two-pixel steps.
static void ridge(const uint8_t *peaks, uint8_t ink) {
    for (unsigned i = 0; i < 20; ++i) {
        unsigned a = peaks[i], b = peaks[i + 1];
        for (unsigned j = 0; j < 8; ++j) {
            unsigned h = (a * (8 - j) + b * j) >> 3;
            gpu_fill_rect(i * 16 + j * 2, 144 - h, 2, h, ink);
        }
    }
}

static void pine(unsigned x, unsigned base, unsigned size) {
    gpu_fill_rect(x - 1, base - size * 8, 2, size * 8, NIGHT);
    for (unsigned i = 0; i < size * 3; ++i) {
        unsigned w = 1 + i / 2 + i % size / 2;
        gpu_fill_rect(x - w, base - size * 8 + i * 2, w * 2 + 1, 2, NIGHT);
    }
}

static void landscape(unsigned t) {
    static const uint8_t distant[] =
        {32,42,38,53,47,63,48,41,29,35,21,25,14,8,17,13,24,37,32,42,36};
    static const uint8_t near[] =
        {47,38,29,24,32,20,23,12,9,2,6,1,0,0,0,4,7,16,22,16,28};
    for (unsigned i = 0; i < 14; ++i)
        gpu_fill_rect(0, i * 18, WIDTH, 18, i);

    // Stepped sun, moving wisps, then mountains in front of the disk.
    static const uint8_t radius[] = {6,11,15,18,20,21,22,22,22,22,21,20,18,15,11,6};
    for (unsigned i = 0; i < 16; ++i)
        gpu_fill_rect(217 - radius[i], 95 + i * 3, radius[i] * 2, 3, LIGHT);
    for (unsigned i = 0; i < 6; ++i) {
        int x = (int)(((t >> 2) + i * 67) % 400) - 80;
        unsigned y = 41 + (i * 47) % 72;
        unsigned left = x < 0 ? 0 : x;
        if (x + 64 > 0) gpu_fill_rect(left, y, x + 64 - left, 2, CORAL);
        gpu_fill_rect(x + 19, y - 3, 28, 3, CORAL);
        gpu_fill_rect(x + 36, y + 4, 40, 1, GOLD);
    }
    ridge(distant, FAR);
    ridge(near, NEAR);
    for (unsigned i = 0; i < 3; ++i) {
        unsigned x = 105 + i * 13, y = i == 1 ? 49 : 55;
        gpu_line(x - 4, y - 2, x, y + 1, SHORE);
        gpu_line(x, y + 1, x + 4, y - 2, SHORE);
    }

    // Broken highlights reflected in the lake.
    for (unsigned i = 0; i < 30; ++i) {
        unsigned phase = (i * 37 + (t >> 1)) & 31;
        unsigned offset = phase < 16 ? phase : 31 - phase;
        unsigned w = 42 - i;
        gpu_fill_rect(209 + offset - w / 2, 144 + 3 * i, w, 2, i < 10 ? GOLD : CORAL);
        gpu_fill_rect((i * 57 + offset) % WIDTH, 147 + 3 * i, 17, 1, 10);
    }
    for (unsigned i = 0; i < 24; ++i) {
        gpu_fill_rect(0, 168 + 3 * i, 10 + i * 6, 3, SHORE);
        gpu_fill_rect(302 - i * 2, 168 + 3 * i, 18 + i * 2, 3, SHORE);
    }
    pine(19, 190, 12);
    pine(43, 197, 8);
    pine(69, 210, 6);
    pine(302, 203, 10);
    pine(277, 221, 6);
    gpu_fill_rect(0, 220, 112, 20, NIGHT);
    gpu_text(8, 222, "GENESIS", GOLD, 0);
}

void show_landscape(void) {
    colors();
    unsigned layers = WORLD;
    for (unsigned frame = 0; ; ++frame) {
        landscape(frame);
        gpu_present(layers);
        if (KEY_DATA & 0x100) {
            if (key_read() != ' ') break;
            layers = layers == WORLD ? OVERLAY : WORLD;
        }
    }
    gpu_present(TERMINAL);
}

void show_words(const char *s) {
    colors();
    gpu_clear(NIGHT);
    for (unsigned i = 0; i < 80; ++i)
        gpu_pixel((i * 73) % WIDTH, (i * i * 13 + 11) % HEIGHT, i % 2 ? 2 : 4);

    unsigned n = 0;
    while (s[n]) ++n;
    unsigned scale = n <= 17 ? 2 : 1;
    unsigned rows = (n + 31) / 32;
    unsigned y = (HEIGHT - (rows - 1) * 20 - 16 * scale) / 2;
    while (n) {
        unsigned count = n > 32 ? 32 : n;
        unsigned x = (WIDTH - count * 9 * scale) / 2;
        for (unsigned i = 0; i < count; ++i) {
            gpu_glyph(x, y, *s++, GOLD, scale == 2);
            x += 9 * scale;
        }
        y += 20;
        n -= count;
    }
    gpu_present(WORLD);
    key_read();
    gpu_present(TERMINAL);
}
