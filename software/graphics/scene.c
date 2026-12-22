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

// The low nibble holds a shade, seed selection or plant age.
enum { AIR = 0, SAND = 0x10, WATER = 0x20, ROCK = 0x30, SEED = 0x40,
       HORIZON = 0x80 };
enum { ARROW = ROCK + 5, TILT = ROCK + 9, CLOUD, SEED_KEY, PLAY };
enum { ACTIVE = 1, RUNNING = 2, PLINK = 128, CHIME = 256 };

// A single page flip, then animate the stars and lettering through the palette.
static int prologue(void) {
    enum { STAR = 0x90, TITLE = 0x94, IVORY, JADE, SHADE };
    static const uint16_t glow[] = {0x457,0x679,0x9ac,0xfed,0x9ac,0x679};
    gpu_palette(TITLE, 0xfd8);
    gpu_palette(IVORY, 0xfed);
    gpu_palette(JADE, 0x8e9);
    gpu_palette(SHADE, 0x246);
    for (unsigned i = 0; i < 4; ++i) gpu_palette(STAR + i, glow[i]);
    gpu_clear(AIR);
    for (unsigned i = 0; i < 86; ++i) {
        unsigned x = (i * 127 + 9) % WIDTH, y = (i * i * 13 + i * 7) % 180;
        if (x > 26 && x < 294 && y > 44) continue;
        gpu_pixel(x, y, STAR + i % 4);
    }
    // Two stepped leaves above a gold seed.
    for (unsigned i = 0; i < 5; ++i) {
        gpu_fill_rect(160 + i * 3, 72 - i * 3, 7, 6, JADE);
        gpu_fill_rect(154 - i * 3, 72 - i * 2, 6, 5, JADE);
    }
    gpu_fill_rect(158, 76, 4, 8, JADE);
    gpu_fill_rect(157, 84, 6, 4, TITLE);
    gpu_text(35, 100, "GENESIS", SHADE, 2);
    gpu_text(35, 96, "GENESIS", TITLE, 2);
    gpu_text(52, 161, "A living world on silicon", IVORY, 0);
    gpu_text(70, 211, "Space: Skip  Q: Quit", IVORY, 0);
    gpu_present(WORLD | SKY);
    PANEL = ACTIVE | CHIME;
    uint32_t start = UPTIME_MS;
    unsigned previous = 0;
    for (;;) {
        unsigned tick = (UPTIME_MS - start) >> 7;
        if (tick >= 18) return 1;
        if (KEY_DATA & 0x100) {
            char key = key_read();
            if (key == 'q' || key == 'Q') return 0;
            if (key == ' ') return 1;
        }
        if (tick == previous) continue;
        previous = tick;
        for (unsigned i = 0; i < 4; ++i)
            gpu_palette(STAR + i, glow[(tick + i) % 6]);
        gpu_palette(TITLE, tick == 8 || tick == 9 ? 0xffd : 0xfd8);
    }
}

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
    if (x >= 16 && x >= y + 6) return h < 0 ? RIGHT : LEFT;
    if (y >= 16 && y >= x + 6) return v < 0 ? UP : DOWN;
    return current;
}

static void ledge(unsigned x, unsigned y, unsigned w, unsigned h) {
    gpu_fill_rect(x, y, w, h, ROCK + 1);
    gpu_fill_rect(x, y, w, 2, ROCK + 2);
}

static void garden(const char *words) {
    sand_words(words, SAND);
    // A continuous sandy bed lets even a one-letter world support life.
    for (unsigned i = 0; i < 20; ++i) {
        unsigned edge = i < 10 ? 9 - i : i - 10;
        unsigned h = (edge * edge >> 2) + (i * 7 % 4);
        unsigned y = 212 - h;
        ledge(i * 16, y, 16, 222 - y);
        gpu_fill_rect(i * 16, y - 7, 16, 7, SAND + 2);
        gpu_fill_rect(i * 16, y - 7, 16, 3, SAND + 1);
        gpu_fill_rect(i * 16 + 3, y + 5, 7, 1, ROCK + 2);
    }
}

static void basin(unsigned scene, const char *words, unsigned layers) {
    gpu_clear(AIR);
    // Solid header/footer keep labels stationary even when gravity reverses.
    gpu_fill_rect(0, 0, WIDTH, 18, ROCK);
    gpu_fill_rect(0, 222, WIDTH, 18, ROCK);
    gpu_text(3, 1, "1Sand", scene == 1 ? ROCK + 4 : ROCK + 3, 0);
    gpu_text(53, 1, "2Water", scene == 2 ? ROCK + 4 : ROCK + 3, 0);
    gpu_text(112, 1, "3Mix", scene == 3 ? ROCK + 4 : ROCK + 3, 0);
    gpu_text(153, 1, "4Grow", scene == 4 ? ROCK + 4 : ROCK + 3, 0);
    gpu_glyph(209, 1, 'W', ARROW + UP, 0);
    gpu_glyph(218, 1, 'A', ARROW + LEFT, 0);
    gpu_glyph(227, 1, 'S', ARROW + DOWN, 0);
    gpu_glyph(236, 1, 'D', ARROW + RIGHT, 0);
    gpu_text(254, 1, "T:Tilt", TILT, 0);
    gpu_text(7, 223, "F:Rain", CLOUD, 0);
    gpu_text(70, 223, "G:Seed", SEED_KEY, 0);
    gpu_text(133, 223, "Space", PLAY, 0);
    gpu_text(187, 223, "R:Reset Q:Quit", ROCK + 3, 0);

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
    } else if (scene == 3) {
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
    } else garden(words);
    gpu_present(layers);
}

enum { SUNNY, SHOWERS, THUNDER, STARLIT };

static void sky_colors(unsigned weather) {
    static const uint16_t sky[][15] = {
        // Keep the horizon distinct from the slate ledges and their pale rims.
        [SUNNY]   = {0x47d,0x58e,0x69e,0x7af,0x8bf,0x9cf,0xacf,0xadf,
                     0xbdf,0xbef,0xcef,0xdee,0xefe,0xffe,0xffe},
        [SHOWERS] = {0x447,0x558,0x569,0x66a,0x67a,0x78b,0x89c,0x99c,
                     0x9ac,0xaad,0xabd,0xbcd,0xcce,0xcde,0xcde},
        [THUNDER] = {0x101,0x112,0x112,0x112,0x213,0x213,0x213,0x224,
                     0x224,0x224,0x325,0x335,0x336,0x436,0x537},
        [STARLIT] = {0x112,0x113,0x123,0x124,0x124,0x134,0x135,0x235,
                     0x245,0x246,0x346,0x356,0x456,0x567,0x667}
    };
    for (unsigned i = 0; i < 15; ++i) gpu_palette(HORIZON + i, sky[weather][i]);
}

static void world_colors(void) {
    static const uint16_t plants[] = {
        0x173,0x3a5,0x7d6,0xcf6,0x742,0xc85,0xe46,0xf9b,
        0xd62,0xfb4,0x96e,0xeaf,0x8ce,0xeff,0xff6
    };
    for (unsigned i = 0; i < 15; ++i) gpu_palette(0xa1 + i, plants[i]);
    for (unsigned i = 0; i < 4; ++i) gpu_palette(SEED + i, 0xf96);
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
}

void show_world(const char *s, int story) {
    unsigned scene = story ? 4 : 1;
    int automatic = 1;
    const char *words = *s ? s : "Hello World!";
    world_colors();
    if (story) sky_colors(STARLIT);
    if (story && !prologue()) {
        PANEL = 0;
        gpu_present(TERMINAL);
        return;
    }

    for (;;) {
        unsigned layers = scene == 4 ? WORLD | SKY : WORLD;
        if (scene == 4) sky_colors(SUNNY);
        unsigned frame = 0;
        int rain = 0, sow = 0;
        int paused = scene == 1 || scene == 4;
        int release = story;
        gpu_palette(CLOUD, 0x9ed);
        gpu_palette(SEED_KEY, 0x9ed);
        gpu_palette(PLAY, paused ? 0xfd8 : 0x9ed);
        unsigned color = tilt_color(automatic, ACCEL_SAMPLE);
        gpu_palette(TILT, color);
        highlight(DOWN);
        basin(scene, words, layers);
        enum gravity direction = DOWN, candidate = DOWN;
        unsigned last_seq = 64; // Outside the six-bit sequence range.
        uint32_t last_preview = UPTIME_MS;
        uint32_t start = last_preview;
        for (;;) {
            enum gravity previous = direction;
            int was_raining = rain;
            int resumed = 0;
            if (KEY_DATA & 0x100) {
                char key = key_read();
                if (key >= 'A' && key <= 'Z') key += 'a' - 'A';
                if (key == 'q') {
                    PANEL = 0;
                    gpu_present(TERMINAL);
                    return;
                }
                if (key >= '1' && key <= '4') {
                    scene = key - '0';
                    story = 0;
                    break;
                }
                if (key == 'r') { story = 0; break; }
                if (key == 'f' || key == 'g') {
                    story = 0;
                    release = 0;
                    if (key == 'f') rain = !rain;
                    else sow = 1;
                }
                if (key == ' ') {
                    release = 0;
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
            } else if (release && UPTIME_MS - start >= 1500) {
                release = paused = 0;
                resumed = 1;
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
            // Count simulated frames, so Space freezes the whole sequence.
            if (story && !paused) {
                if (frame == 260) rain = 1;
                if (frame == 335 || frame == 375) sow = 1;
                if (frame == 542) { rain = 0; story = 0; }
            }
            if (scene == 4 && rain != was_raining)
                sky_colors(rain ? SHOWERS : SUNNY);
            gpu_palette(PLAY, paused ? 0xfd8 : 0x9ed);
            gpu_palette(CLOUD, rain ? 0x5cf : 0x9ed);
            gpu_palette(SEED_KEY, sow ? 0xcf6 : 0x9ed);
            PANEL = ACTIVE | (paused ? 0 : RUNNING) | (rain << 2) |
                    (sow && !paused ? PLINK : 0);
            if (!paused) {
                // Odd interval alternates the vertical block alignment.
                unsigned effects = (rain ? RAIN : 0) | (sow ? SOW : 0) |
                                   (frame % 9 == 8 ? GROW : 0);
                gpu_step(direction, effects);
                gpu_present(layers);
                sow = 0;
                ++frame;
            }
        }
    }
}

// Read physical switches on entry and on changes only. Keyboard overrides
// remain in effect until the corresponding group is moved.
static unsigned weather_switch(unsigned pins) {
    return pins & 32 ? 2 : (pins >> 4) & 1;
}

void show_creator(void) {
    static const uint8_t tools[] = { SAND, ROCK + 1, WATER, SEED + 2,
                                     SEED + 3, SEED + 1, AIR, SEED };
    static const char labels[][5] = { "Sand","Rock","H2O","Bud","Tree","Lawn","Rub","Mix" };
    unsigned last = PANEL, tool = last & 7, weather = weather_switch(last);
    unsigned run = (last & 8) != 0;
    world_colors();
    for (;;) {
        unsigned x = 160, y = 170, frame = 0;
        enum gravity gravity = DOWN, candidate = DOWN;
        unsigned seq = 64;
        gpu_clear(AIR);
        gpu_fill_rect(0, 0, WIDTH, 18, ROCK);
        gpu_fill_rect(0, 222, WIDTH, 18, ROCK);
        ledge(0, 210, WIDTH, 12);
        gpu_fill_rect(0, 199, WIDTH, 11, SAND + 2);
        gpu_fill_rect(0, 199, WIDTH, 3, SAND + 1);
        unsigned col = 4;
        for (unsigned i = 0; i < 8; ++i) {
            gpu_text(col, 1, labels[i], ROCK + 3 + i, 0);
            col += (i == 0 || i == 1 || i == 4 || i == 5) ? 43 : 34;
        }
        gpu_text(5, 223, "Sun", 0x3b, 0);
        gpu_text(41, 223, "Rain", 0x3c, 0);
        gpu_text(86, 223, "Storm", 0x3d, 0);
        gpu_text(145, 223, "Run", 0x3e, 0);
        gpu_text(181, 223, "Pause", 0x3f, 0);
        gpu_text(238, 223, "E:Draw Q", ROCK + 2, 0);
        int init = 1, held = 0;
        uint32_t stamp = UPTIME_MS;
        for (;;) {
            unsigned old_tool = tool, old_weather = weather, before = run;
            unsigned pins = PANEL, changed = pins ^ last;
            last = pins;
            if (changed & 7) tool = pins & 7;
            if (changed & 8) run = !!(pins & 8);
            if (changed & 48) weather = weather_switch(pins);
            unsigned move = pins >> 8;
            if (!init && (KEY_DATA & 0x100)) {
                char k = key_read();
                if (k >= 'A' && k <= 'Z') k += 'a' - 'A';
                if (k == 'q') {
                    PANEL = 0;
                    gpu_present(TERMINAL);
                    return;
                }
                if (k == 'r') break;
                if (k >= '1' && k <= '8') tool = k - '1';
                if (k == ' ') run = !run;
                if (k == 'f') weather = (weather + 1) % 3;
                if (k == 'w') move |= 1;
                if (k == 's') move |= 2;
                if (k == 'a') move |= 4;
                if (k == 'd') move |= 8;
                if (k == 'e') move |= 16;
            }
            if ((move & 1) && y >= 22) y -= 4;
            if ((move & 2) && y < 218) y += 4;
            if ((move & 4) && x >= 4) x -= 4;
            if ((move & 8) && x < 316) x += 4;
            int paint = (move & 16) && (!held || tools[tool] < SEED);
            if (init || old_tool != tool)
                for (unsigned i = 0; i < 8; ++i)
                    gpu_palette(ROCK + 3 + i, i == tool ? 0xfd8 : 0x899);
            if (init || old_weather != weather) {
                sky_colors(weather);
                for (unsigned i = 0; i < 3; ++i)
                    gpu_palette(0x3b + i, i == weather ? 0x5df : 0x678);
            }
            if (init || before != run) {
                gpu_palette(0x3e, run ? 0xcf6 : 0x678);
                gpu_palette(0x3f, run ? 0x678 : 0xfd8);
            }
            gpu_pointer(x,y);
            PANEL = ACTIVE | (run ? RUNNING : 0) | weather << 2 | tool << 4 |
                    ((paint && !held) || tool != old_tool || weather != old_weather ? PLINK : 0);
            if (init) {
                gpu_present(WORLD | SKY | POINTER);
                init = 0;
                continue;
            }
            held = (move & 16) != 0;
            if (!(pins & 128)) {
                gravity = candidate = DOWN;
                seq = 64;
            } else {
                uint32_t sample = ACCEL_SAMPLE;
                if (!(sample & ACCEL_VALID)) candidate = gravity;
                else if (seq != ACCEL_SEQ(sample)) {
                    seq = ACCEL_SEQ(sample);
                    enum gravity next = tilt_direction(sample, gravity);
                    if (candidate == next) gravity = next;
                    candidate = next;
                }
            }
            if (run || paint) {
                unsigned flags = run ? (weather ? RAIN : 0) | (weather == 2 ? STORM : 0) |
                                       (++frame % 9 == 0 ? GROW : 0) : FROZEN;
                if (paint) flags |= PAINT | ((unsigned)tools[tool] << 8);
                gpu_step(gravity, flags);
                gpu_present(WORLD | SKY | POINTER);
            } else {
                while (UPTIME_MS - stamp < 16 && !(KEY_DATA & 0x100)) {}
            }
            stamp = UPTIME_MS;
        }
    }
}
