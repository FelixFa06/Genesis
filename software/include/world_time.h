#ifndef GENESIS_WORLD_TIME_H
#define GENESIS_WORLD_TIME_H

#include "board.h"

// Common integer scales keep both fractional positions across speed changes.
enum { HALF_HOUR = 3750, DAY = 48 * HALF_HOUR, SEASON = 1080000 };
static const uint8_t hours[] = {10, 13, 18, 24, 32, 36, 39, 44};

struct world_time {
    uint32_t last, day, year, animation;
    unsigned dial;
};

static inline void start_time(struct world_time *t, uint32_t now, unsigned pins) {
    t->last = now;
    t->day = DAY / 2;
    t->year = t->animation = 0;
    t->dial = SEASON_DIAL(pins);
}

// Call even during pause to discard elapsed wall time. Return the current
// keyframe, with the overnight interval spanning midnight.
static inline unsigned advance_time(struct world_time *t, uint32_t now, unsigned pins,
                                    int running, char key) {
    static const uint8_t day_rate[] = {0,9,3,1}, year_rate[] = {0,27,6,2};
    unsigned mode = CLOCK_MODE(pins), dial = SEASON_DIAL(pins);
    uint32_t dt = now - t->last;
    t->last = now;
    if (running) {
        t->animation += dt;
        t->day = (t->day + dt * day_rate[mode]) % DAY;
        t->year = (t->year + dt * year_rate[mode]) % (4 * SEASON);
    }
    if (dial != t->dial) t->year = dial * SEASON;
    else if (key == 'c') t->year = ((t->year / SEASON + 1) & 3) * SEASON;
    t->dial = dial;
    unsigned next = 0;
    while (next < 8 && t->day >= hours[next] * HALF_HOUR) ++next;
    if (key == 'n') {
        t->day = hours[next & 7] * HALF_HOUR;
        ++next;
    }
    return (next - 1) & 7;
}
#endif
