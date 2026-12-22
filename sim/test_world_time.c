// Host-side test of the exact clock used by the firmware. No MMIO reads.
#include <assert.h>
#include <stdio.h>
#include "world_time.h"

int main(void) {
    static const unsigned day_ms[] = {0,20000,60000,180000};
    static const unsigned season_ms[] = {0,40000,180000,540000};
    struct world_time t;
    for (unsigned m = 1; m <= 3; ++m) {
        unsigned pins = m << 13;
        start_time(&t,0,pins);
        advance_time(&t,day_ms[m]/2 - 1,pins,1,0);
        assert(t.day > DAY - 10);
        assert(advance_time(&t,day_ms[m]/2,pins,1,0) == 7 && t.day == 0);
        advance_time(&t,day_ms[m],pins,1,0);
        assert(t.day == DAY/2);
        for (unsigned s = 1; s <= 4; ++s) {
            advance_time(&t,s*season_ms[m]-1,pins,1,0);
            assert(t.year / SEASON == s-1);
            advance_time(&t,s*season_ms[m],pins,1,0);
            assert(t.year == (s%4)*SEASON && t.day == DAY/2);
        }
    }
    start_time(&t,UINT32_MAX-4,0);
    advance_time(&t,5,1u<<13,1,0);
    assert(t.day == DAY/2+90 && t.year == 270 && t.animation == 10);
    advance_time(&t,15,2u<<13,1,0);
    advance_time(&t,25,3u<<13,1,0);
    advance_time(&t,1025,0,1,0);
    assert(t.day == DAY/2+130 && t.year == 350 && t.animation == 1030);
    advance_time(&t,2025,1u<<13,0,0);
    assert(t.day == DAY/2+130 && t.year == 350 && t.animation == 1030);
    advance_time(&t,2026,1u<<13,1,0);
    assert(t.day == DAY/2+139 && t.year == 377 && t.animation == 1031);
    for (unsigned i = 0; i < 8; ++i) {
        unsigned k = (i+4)%8;
        assert(advance_time(&t,2026,0,0,'n') == k);
        assert(t.day == hours[k]*HALF_HOUR && t.year == 377);
    }
    unsigned dial = 3u<<15;
    advance_time(&t,2026,dial,0,0);
    assert(t.year == 3*SEASON);
    advance_time(&t,2026,dial,0,'c');
    assert(t.year == 0 && t.day == DAY/2);
    advance_time(&t,42026,dial | (1u<<13),1,0);
    assert(t.year == SEASON && t.day == DAY/2);
    puts("PASS world clock rates, boundaries, switches, pause and preview");
    return 0;
}
