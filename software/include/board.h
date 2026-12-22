#ifndef GENESIS_BOARD_H
#define GENESIS_BOARD_H

#include <stdint.h>

#define MMIO32(addr) (*(volatile uint32_t *)(addr))
#define KEY_DATA    MMIO32(0x10000000u)
#define UPTIME_MS   MMIO32(0x10000004u)
#define ROW_BASE    MMIO32(0x10000008u)
#define ROW_TITLE   (1u << 5)  // Highlight the first visible row until clear or scroll.
#define CURSOR      MMIO32(0x1000000cu)
#define ACCEL_SAMPLE MMIO32(0x10000010u) // Atomic snapshot, no read side effects.
#define PANEL       MMIO32(0x10000014u) // Read switches/buttons, write light and sound.
#define CLOCK_MODE(p) (((p) >> 13) & 3u) // SW9:8 above the five buttons
#define SEASON_DIAL(p) (((p) >> 15) & 3u) // SW11:10, use changes only
#define PANEL_WINTER (1u << 9)
#define ACCEL_VALID (1u << 31)
#define ACCEL_FAULT (1u << 30)
#define ACCEL_SEQ(s) (((s) >> 24) & 63u)
#define ACCEL_X(s)  ((int8_t)(s))
#define ACCEL_Y(s)  ((int8_t)((s) >> 8))
#define ACCEL_Z(s)  ((int8_t)((s) >> 16))
#define TEXT        ((volatile uint8_t *)0x20000000u)
#define GPU_COMMAND MMIO32(0x30000000u) // Read bit 0 for BUSY.
#define GPU_POS     MMIO32(0x30000004u)
#define GPU_ARG     MMIO32(0x30000008u)
#define GPU_PALETTE MMIO32(0x3000000cu)
#define COLS        70u
#define ROWS        30u
#define RING_ROWS   32u

static inline char key_read(void) {
    uint32_t event;
    do {
        event = KEY_DATA;
    } while (!(event & 0x100u));
    KEY_DATA = 1;
    return (char)(event & 0xff);
}
#endif
