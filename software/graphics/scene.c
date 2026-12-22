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
            gpu_glyph(x, y, *s++, ink, scale == 2 ? 1u : 0u);
            x += 9 * scale;
        }
        y += 20;
        n -= count;
    }
}

// Length of the next wrapped line, preferring a space boundary.
static unsigned next_line(const char *s, unsigned limit, unsigned *step) {
    unsigned n = 0, cut = 0;
    while (s[n] && n < limit) {
        if (s[n] == ' ') cut = n;
        ++n;
    }
    if (s[n] && cut) n = cut;
    unsigned used = n;
    while (s[used] == ' ') ++used;
    *step = used;
    return n;
}

static unsigned line_count(const char *s, unsigned limit) {
    unsigned lines = 0;
    while (*s) {
        unsigned step;
        next_line(s, limit, &step);
        s += step;
        ++lines;
    }
    return lines;
}

// Fit world text into the area above the platforms, up to 4x.
static void sand_words(const char *s, uint8_t ink) {
    if (!*s) return;
    enum { TOP = 20, BOX_H = 136, GAP = 4 };
    unsigned zoom = 0, limit = 32, lines = 1, total = 16;
    for (int z = 2; z >= 0; --z) {
        limit = (WIDTH - 32) / (9u << z);
        lines = line_count(s, limit);
        total = lines * (16u << z) + (lines - 1) * GAP;
        if (total <= BOX_H || z == 0) {
            zoom = (unsigned)z;
            break;
        }
    }
    unsigned y = total < BOX_H ? TOP + (BOX_H - total) / 2 : TOP;
    unsigned row_h = 16u << zoom;
    unsigned unit = 9u << zoom;
    while (*s) {
        unsigned step;
        unsigned len = next_line(s, limit, &step);
        unsigned x = (WIDTH - len * unit) / 2;
        for (unsigned i = 0; i < len; ++i) {
            gpu_glyph(x, y, *s++, ink, zoom);
            x += unit;
        }
        s += step - len;
        y += row_h + GAP;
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
enum { ARROW = ROCK + 5, TILT = ROCK + 9 };

// The four direction letters use separate rock shades in STEP encoding order.
static void highlight(enum gravity direction) {
    for (unsigned i = DOWN; i <= RIGHT; ++i)
        gpu_palette(ARROW + i, i == direction ? 0xfd8 : 0x899);
}

static unsigned tilt_color(int automatic, uint32_t sample) {
    if (!automatic) return 0x567;
    if (sample & ACCEL_FAULT) return 0xf83;
    return sample & ACCEL_VALID ? 0x5df : 0xbbb;
}

// Return the current direction in the flat and diagonal dead zones.
static enum gravity tilt_direction(uint32_t sample, enum gravity current) {
    // Board orientation with the slide switches nearest the player.
    int h = ACCEL_Y(sample), v = ACCEL_X(sample);
    int x = h < 0 ? -h : h, y = v < 0 ? -v : v;
    if (x >= 16 && x >= y + 6) return h < 0 ? LEFT : RIGHT;
    if (y >= 16 && y >= x + 6) return v < 0 ? UP : DOWN;
    return current;
}

static void ledge(unsigned x, unsigned y, unsigned w, unsigned h) {
    gpu_fill_rect(x, y, w, h, ROCK + 1);
    gpu_fill_rect(x, y, w, 2, ROCK + 2);
}

static void basin(unsigned scene, const char *words) {
    gpu_clear(AIR);
    // Solid header/footer keep labels stationary even when gravity reverses.
    gpu_fill_rect(0, 0, WIDTH, 18, ROCK);
    gpu_fill_rect(0, 222, WIDTH, 18, ROCK);
    gpu_text(11, 1, "1 Sand", scene == 1 ? ROCK + 4 : ROCK + 3, 0);
    gpu_text(74, 1, "2 Water", scene == 2 ? ROCK + 4 : ROCK + 3, 0);
    gpu_text(146, 1, "3 Mix", scene == 3 ? ROCK + 4 : ROCK + 3, 0);
    gpu_glyph(209, 1, 'W', ARROW + UP, 0);
    gpu_glyph(218, 1, 'A', ARROW + LEFT, 0);
    gpu_glyph(227, 1, 'S', ARROW + DOWN, 0);
    gpu_glyph(236, 1, 'D', ARROW + RIGHT, 0);
    gpu_text(254, 1, "T:Tilt", TILT, 0);
    gpu_text(11, 223, "Space: Run/Pause R: Reset Q: Quit", ROCK + 3, 0);

    if (scene == 1) {
        sand_words(words, SAND);
        for (unsigned i = 0; i < 7; ++i)
            ledge(27 + 41 * i, 162 + (i & 1) * 12, 20, 6);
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
    int automatic = 1;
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
        unsigned color = tilt_color(automatic, ACCEL_SAMPLE);
        gpu_palette(TILT, color);
        highlight(DOWN);
        basin(scene, words);
        enum gravity direction = DOWN, candidate = DOWN;
        unsigned last_seq = 64; // Outside the six-bit sequence range.
        uint32_t last_preview = UPTIME_MS;
        int paused = scene == 1;
        for (;;) {
            enum gravity previous = direction;
            int resumed = 0;
            if (KEY_DATA & 0x100) {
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
                if (key == ' ') {
                    paused = !paused;
                    resumed = !paused;
                }
                if (key == 'w' || key == 'a' || key == 's' || key == 'd') {
                    direction = key == 'w' ? UP : key == 'a' ? LEFT :
                                key == 's' ? DOWN : RIGHT;
                    automatic = 0;
                }
                if (key == 't' && !automatic) {
                    automatic = 1;
                    candidate = direction;
                    last_seq = 64;
                }
            } else if (paused && UPTIME_MS - last_preview < 16) {
                continue;
            }

            // Preview with live palette writes only. The first step after Space
            // uses the direction the player saw while paused.
            last_preview = UPTIME_MS;
            uint32_t sample = ACCEL_SAMPLE;
            unsigned next_color = tilt_color(automatic, sample);
            if (color != next_color) {
                color = next_color;
                gpu_palette(TILT, color);
            }
            if (!automatic || !(sample & ACCEL_VALID)) {
                candidate = direction;
                last_seq = 64;
            } else if (!resumed && ACCEL_SEQ(sample) != last_seq) {
                last_seq = ACCEL_SEQ(sample);
                enum gravity next = tilt_direction(sample, direction);
                if (next == candidate) direction = next;
                candidate = next;
            }
            if (previous != direction) highlight(direction);
            if (!paused) {
                gpu_step(direction);
                gpu_present(WORLD);
            }
        }
    }
}
