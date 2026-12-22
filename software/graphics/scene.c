#include "board.h"
#include "gpu.h"
#include "scene.h"
#include "world_time.h"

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
    // Keep the title's blue-green bands independent of garden lighting.
    static const uint16_t starlit[15] = {
        0x112,0x113,0x123,0x124,0x124,0x134,0x135,0x235,
        0x245,0x246,0x346,0x356,0x456,0x567,0x667
    };
    static const uint16_t glow[] = {0x457,0x679,0x9ac,0xfed,0x9ac,0x679};
    for (unsigned i = 0; i < 15; ++i) gpu_palette(HORIZON + i, starlit[i]);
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
    gpu_text(4, 223, "F:", ROCK + 3, 0);
    gpu_text(22, 223, "Rain", CLOUD, 0);
    gpu_text(61, 223, "Snow", 0x3d, 0);
    gpu_text(105, 223, "G:Seed", SEED_KEY, 0);
    gpu_text(169, 223, "Space", PLAY, 0);
    gpu_text(223, 223, "R:Reset Q", ROCK + 3, 0);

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

// Spread RGB444 into byte lanes for one shared Q4 interpolation. The
// weighted sum in each lane is at most 240, so no carry crosses a channel.
static unsigned lanes(unsigned c) {
    return ((c & 0xf00) << 8) | ((c & 0xf0) << 4) | (c & 15);
}

static unsigned mix(unsigned a, unsigned b, unsigned t) {
    unsigned p = lanes(a);
    p = (p << 4) + (lanes(b) - p) * t + 0x080808;
    return ((p >> 12) & 0xf00) | ((p >> 8) & 0xf0) | ((p >> 4) & 15);
}

enum { SNOW = 0xb0, AUTUMN = 0xd0, STAR_INK = 0xe0, WINTER = 3 };
static struct world_time clock_state;
static unsigned last_light;

// Keep the control bar (30, 33..3f and c0..c2) out of the lighting pass.
static void materials(unsigned season, unsigned tint, unsigned strength) {
    static const uint16_t greens[][4] = {
        {0x173,0x3a5,0x7d6,0xcf6}, {0x063,0x194,0x4b4,0x9e5},
        {0x363,0x684,0xab5,0xfd6}, {0x154,0x286,0x6b9,0xbec}
    };
    // Each run starts with its palette index.
    static const uint16_t colors[] = {
        SAND,0xfd8,0xfb4,0xe93, WATER,0x28c,0x5cf, ROCK+1,0x456,0x899,
        SEED,0xf96,0xf96,0xf96,0xf96, SNOW,0xeff,
        0xa5,0x742,0xc85,0xe46,0xf9b,0xd62,0xfb4,0x96e,0xeaf,0x8ce,0xeff,0xff6,
        AUTUMN,0xb52,0xe82,0xfb3,0xff8,0x923,0xd43,0xf74,0xfc6,0x813,0xc23,0xe45,0xf98
    };
    static const uint8_t lengths[] = {3,2,2,4,1,11,12};
    const uint16_t *p = colors;
    for (unsigned i = 0; i < sizeof lengths; ++i) {
        unsigned index = *p++;
        for (unsigned j = 0; j < lengths[i]; ++j)
            gpu_palette(index + j, mix(*p++, tint, strength));
    }
    for (unsigned i = 0; i < 4; ++i)
        gpu_palette(0xa1 + i, mix(greens[season][i], tint, strength));
}

static void world_colors(void) {
    materials(0,0,0);
    gpu_palette(AIR, 0x123);
    gpu_palette(ROCK, 0x112);
    gpu_palette(ROCK + 3, 0x9ed);
    gpu_palette(ROCK + 4, 0xfd8);
}

static void lighting(unsigned season, unsigned weather, unsigned k, unsigned f, unsigned moon) {
    // Zenith, horizon, ambient tint and tint strength. Keyframe 7 wraps to 0.
    static const uint16_t keys[][4] = {
        {0x435,0xd9c,0x649,6}, {0x967,0xffb,0xf85,4},
        {0x58e,0xdff,0xfda,1}, {0x47d,0xdff,0xfff,0},
        {0x57c,0xfec,0xfb7,2}, {0x835,0xfa5,0xf64,5},
        {0x314,0xc58,0x836,6}, {0x002,0x328,0x347,7}
    };
    static const uint16_t sky[][3] = {
        {0x48d,0xcff,0xffe}, {0x14e,0xaff,0xfff},
        {0xa56,0xfd7,0xfd9}, {0x79d,0xbef,0xdce}
    };
    const uint16_t *a = keys[k], *b = keys[(k + 1) & 7];
    unsigned dim = (a[3] * (16 - f) + b[3] * f + 8) >> 4;
    unsigned influence = season == 0 ? 0 : 8 - dim;
    unsigned top = mix(mix(a[0],b[0],f),sky[season][0],influence);
    unsigned base = mix(mix(a[1],b[1],f),sky[season][1],influence);
    unsigned cloud = mix(sky[season][2],base,5 + dim);
    unsigned shade = mix(0x447,0x102,dim * 2);
    top = mix(top,shade,weather * 4);
    base = mix(base,shade,weather * 4);
    cloud = mix(cloud,shade,weather * 5);
    unsigned tint = mix(mix(a[2],b[2],f),shade,weather * 6);
    unsigned rock = mix(0x456,tint,dim + weather);
    unsigned rim = mix(0x899,tint,dim + weather);
    for (unsigned i = 0; i < 15; ++i) {
        unsigned band = mix(top,base,i + (i >> 3));
        // RGB444 rounding can collapse a dusk band onto a ledge shade.
        if (band == rock || band == rim) band ^= 2;
        gpu_palette(HORIZON + i, band);
    }
    gpu_palette(STAR_INK,0x99d);
    gpu_palette(STAR_INK + 1,0xffd);
    gpu_palette(STAR_INK + 2,mix(top,moon ? 0x9be : 0xfd6,moon ? 5 : 10));
    gpu_palette(STAR_INK + 3,mix(moon ? 0xdef : 0xffc,cloud,weather * 6));
    gpu_palette(STAR_INK + 4,mix(cloud,top,6));
    gpu_palette(STAR_INK + 5,cloud);
    materials(season,tint,dim + weather);
}

static void begin_garden(void) {
    start_time(&clock_state, UPTIME_MS, PANEL);
    last_light = ~0u;
}

// The moon crosses from 19:00 to 05:00. Body X includes a 20-cell margin.
static unsigned environment(unsigned pins, int running, char key, unsigned weather) {
    struct world_time *t = &clock_state;
    unsigned k = advance_time(t, UPTIME_MS, pins, running, key);
    unsigned season = t->year / SEASON;
    unsigned begin = hours[k] * HALF_HOUR;
    unsigned end = hours[(k + 1) & 7] * HALF_HOUR + (k == 7 ? DAY : 0);
    unsigned now = t->day + (t->day < begin ? DAY : 0);
    unsigned f = (now - begin) * 16 / (end - begin);
    unsigned moon = t->day < 10 * HALF_HOUR || t->day >= 38 * HALF_HOUR;
    unsigned id = (((season * 3 + weather) * 8 + k) * 16 + f) * 2 + moon;
    if (id != last_light) {
        lighting(season,weather,k,f,moon);
        last_light = id;
    }
    unsigned arc = moon ? (t->day + 10 * HALF_HOUR) % DAY : t->day - 10 * HALF_HOUR;
    unsigned x = arc * 360 / ((moon ? 20 : 28) * HALF_HOUR);
    int dx = (int)x - 180;
    unsigned stars = k == 7 ? 3 : k == 6 ? 1 + (f >> 3) : k == 0 ? 2 - (f >> 3) : 0;
    gpu_environment(x, 38 + (dx * dx / 200), season, (t->year / (SEASON/4)) & 3,
                    t->animation >> 6, stars, moon, weather);
    return season == WINTER ? PANEL_WINTER : 0;
}

void show_world(const char *s, int story) {
    unsigned scene = story ? 4 : 1;
    int automatic = 1;
    const char *words = *s ? s : "Hello World!";
    if (story) world_colors();
    if (story && !prologue()) {
        PANEL = 0;
        gpu_present(TERMINAL);
        return;
    }

    for (;;) {
        unsigned layers = scene == 4 ? WORLD | SKY : WORLD;
        if (scene == 4) {
            begin_garden();
            if (story) clock_state.day = 10 * HALF_HOUR;
            environment(PANEL,0,0,0);
        } else world_colors();
        unsigned frame = 0;
        int rain = 0, sow = 0;
        int paused = scene == 1 || scene == 4;
        int release = story;
        gpu_palette(CLOUD, 0x9ed);
        gpu_palette(0x3d, 0x112);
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
            char key = 0;
            int resumed = 0;
            if (KEY_DATA & 0x100) {
                key = key_read();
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
                if (scene == 4 && (key == 'n' || key == 'c')) story = release = 0;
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

            // Preview with live GPU registers only. The first step after Space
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
            unsigned winter = 0;
            if (scene == 4) {
                unsigned pins = PANEL;
                if (story && SEASON_DIAL(pins) != clock_state.dial) story = release = 0;
                if (story) {
                    // Sunrise reaches noon in 420 running frames.
                    if (!paused && frame <= 420) clock_state.day = 10 * HALF_HOUR + frame * 125;
                    pins &= ~(3u << 13);
                }
                winter = environment(pins,!paused && !resumed,key,rain);
            }
            gpu_palette(PLAY, paused ? 0xfd8 : 0x9ed);
            gpu_palette(CLOUD, winter ? 0x112 : rain ? 0x5cf : 0x9ed);
            gpu_palette(0x3d, winter ? (rain ? 0x5cf : 0x9ed) : 0x112);
            gpu_palette(SEED_KEY, sow ? 0xcf6 : 0x9ed);
            PANEL = ACTIVE | winter | (paused ? 0 : RUNNING) | (rain << 2) |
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

// The footer font has seven ink columns. Leave one blank between letters.
static void creator_hint(unsigned x, const char *s, uint8_t color) {
    while (*s) {
        gpu_glyph(x, 223, *s++, color, 0);
        x += 8;
    }
}

void show_creator(void) {
    static const uint8_t tools[] = { SAND, ROCK + 1, WATER, SEED + 2,
                                     SEED + 3, SEED + 1, AIR, SNOW };
    static const char labels[][5] = { "Sand","Rock","H2O","Bud","Tree","Lawn","Rub","Snow" };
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
        unsigned col = 5;
        for (unsigned i = 0; i < 8; ++i) {
            gpu_text(col, 1, labels[i], ROCK + 3 + i, 0);
            col += labels[i][3] ? 43 : 34;
        }
        creator_hint(5, "Sun", 0x3b);
        creator_hint(34, "Rain", 0x3c);
        creator_hint(66, "+", 0x3d);
        creator_hint(79, "Snow", 0xc0);
        creator_hint(111, "+", 0xc2);
        creator_hint(130, "Run", 0x3e);
        creator_hint(159, "Pause", 0x3f);
        creator_hint(211, "E:Draw Q:Exit", 0xc1);
        gpu_palette(0xc1, 0x9ed);
        begin_garden();
        unsigned winter = 0;
        int init = 1, held = 0;
        uint32_t stamp = UPTIME_MS;
        for (;;) {
            unsigned old_tool = tool, old_weather = weather, before = run;
            unsigned pins = PANEL, changed = pins ^ last;
            last = pins;
            if (changed & 7) tool = pins & 7;
            if (changed & 8) run = !!(pins & 8);
            if (changed & 48) weather = weather_switch(pins);
            unsigned move = (pins >> 8) & 31;
            char k = 0;
            if (!init && (KEY_DATA & 0x100)) {
                k = key_read();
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
            int seed = (tools[tool] >> 4) == (SEED >> 4);
            int paint = (move & 16) && (!held || !seed);
            if (init || old_tool != tool)
                for (unsigned i = 0; i < 8; ++i)
                    gpu_palette(ROCK + 3 + i, i == tool ? 0xfd8 : 0x899);
            unsigned previous_winter = winter;
            winter = environment(pins,!init && run && before,k,weather);
            if (init || old_weather != weather || previous_winter != winter) {
                unsigned wet = weather ? 0x5df : 0x899;
                gpu_palette(0x3b, weather ? 0x899 : 0x5df);
                gpu_palette(0x3c, winter ? 0x456 : wet);
                gpu_palette(0xc0, winter ? wet : 0x456);
                gpu_palette(0x3d, !winter && weather == 2 ? 0x5df : 0x112);
                gpu_palette(0xc2, winter && weather == 2 ? 0x5df : 0x112);
            }
            if (init || before != run) {
                gpu_palette(0x3e, run ? 0xcf6 : 0x678);
                gpu_palette(0x3f, run ? 0x678 : 0xfd8);
            }
            gpu_pointer(x,y);
            PANEL = ACTIVE | winter | (run ? RUNNING : 0) | weather << 2 | tool << 4 |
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
