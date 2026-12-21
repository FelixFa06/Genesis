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

static void centered_words(const char *s, unsigned center_y, uint8_t ink) {
    unsigned n = 0;
    while (s[n]) ++n;
    unsigned scale = n <= 17 ? 2 : 1;
    unsigned rows = (n + 31) / 32;
    unsigned y = center_y - (rows - 1) * 10 - 8 * scale;
    while (n) {
        unsigned count = n > 32 ? 32 : n;
        unsigned x = (WIDTH - count * 9 * scale) / 2;
        for (unsigned i = 0; i < count; ++i) {
            gpu_glyph(x, y, *s++, ink, scale == 2);
            x += 9 * scale;
        }
        y += 20;
        n -= count;
    }
}

void show_words(const char *s) {
    colors();
    gpu_clear(NIGHT);
    for (unsigned i = 0; i < 80; ++i)
        gpu_pixel((i * 73) % WIDTH, (i * i * 13 + 11) % HEIGHT, i % 2 ? 2 : 4);
    centered_words(s, HEIGHT / 2, GOLD);
    gpu_present(WORLD);
    key_read();
    gpu_present(TERMINAL);
}

// In world mode the high nibble is the material, the low nibble is its shade.
enum { AIR = 0, SAND = 0x10, WATER = 0x20, ROCK = 0x30 };

static void ledge(unsigned x, unsigned y, unsigned w, unsigned h) {
    gpu_fill_rect(x, y, w, h, ROCK + 1);
    gpu_fill_rect(x, y, w, 2, ROCK + 2);
}

static void basin(unsigned scene, const char *words) {
    gpu_clear(AIR);
    // Solid header/footer keep labels stationary even when gravity reverses.
    gpu_fill_rect(0, 0, WIDTH, 18, ROCK);
    gpu_fill_rect(0, 222, WIDTH, 18, ROCK);
    gpu_text(6, 1, "1 Sand", scene == 1 ? ROCK + 4 : ROCK + 3, 0);
    gpu_text(78, 1, "2 Water", scene == 2 ? ROCK + 4 : ROCK + 3, 0);
    gpu_text(159, 1, "3 Mix", scene == 3 ? ROCK + 4 : ROCK + 3, 0);
    gpu_text(222, 1, "WASD: Tilt", ROCK + 3, 0);
    gpu_text(11, 223, "Space: Run/Pause R: Reset Q: Quit", ROCK + 3, 0);

    if (scene == 1) {
        centered_words(words, 65, SAND);
        for (unsigned i = 0; i < 7; ++i)
            ledge(27 + 41 * i, 119 + (i % 3) * 16, 20, 6);
        ledge(0, 183, 70, 39);
        ledge(250, 183, 70, 39);
    } else if (scene == 2) {
        gpu_fill_rect(5, 26, 98, 52, WATER);
        gpu_fill_rect(5, 26, 98, 3, WATER + 1);
        ledge(0, 78, 85, 144);
        ledge(85, 124, 85, 98);
        ledge(170, 169, 56, 53);
    } else {
        gpu_fill_rect(0, 151, WIDTH, 71, WATER);
        gpu_fill_rect(0, 151, WIDTH, 3, WATER + 1);
        for (unsigned i = 0; i < 64; ++i)
            gpu_fill_rect((i * 73) % WIDTH, 158 + (i * 23) % 60, 9, 1, WATER + 1);
        for (unsigned i = 0; i < 12; ++i)
            gpu_fill_rect(87 + i * 3, 33 + i * 4, 146 - i * 6, 4, SAND + (i % 3));
        ledge(60, 106, 83, 7);
        ledge(177, 106, 83, 7);
        ledge(0, 191, 52, 31);
        ledge(268, 191, 52, 31);
    }
    gpu_present(WORLD);
}

void show_world(const char *s) {
    unsigned scene = *s ? 1 : 3;
    const char *words = *s ? s : "Hello World!";
    gpu_palette(AIR, 0x123);
    gpu_palette(SAND, 0xfd8);
    gpu_palette(SAND + 1, 0xfb4);
    gpu_palette(SAND + 2, 0xe93);
    gpu_palette(WATER, 0x28c);
    gpu_palette(WATER + 1, 0x5cf);
    gpu_palette(ROCK, 0x112);
    gpu_palette(ROCK + 1, 0x456);
    gpu_palette(ROCK + 2, 0x899);
    gpu_palette(ROCK + 3, 0x9ed);
    gpu_palette(ROCK + 4, 0xfd8);

    for (;;) {
        basin(scene, words);
        enum gravity direction = DOWN;
        int paused = scene == 1;
        for (;;) {
            if (paused || (KEY_DATA & 0x100)) {
                char key = key_read();
                if (key >= 'A' && key <= 'Z') key += 'a' - 'A';
                if (key == 'q') {
                    gpu_present(TERMINAL);
                    return;
                }
                if (key >= '1' && key <= '3') {
                    scene = key - '0';
                    break;
                }
                if (key == 'r') break;
                if (key == ' ') paused = !paused;
                if (key == 'w') direction = UP;
                if (key == 'a') direction = LEFT;
                if (key == 's') direction = DOWN;
                if (key == 'd') direction = RIGHT;
            }
            if (!paused) {
                gpu_step(direction);
                gpu_present(WORLD);
            }
        }
    }
}
