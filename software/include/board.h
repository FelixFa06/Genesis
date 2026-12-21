#ifndef GENESIS_BOARD_H
#define GENESIS_BOARD_H

#include <stdint.h>

#define MMIO32(addr) (*(volatile uint32_t *)(addr))
#define KEY_DATA    MMIO32(0x10000000u)
#define UPTIME_MS   MMIO32(0x10000004u)
#define ROW_BASE    MMIO32(0x10000008u)
#define ROW_TITLE   (1u << 5)  // Highlight the first visible row until clear or scroll.
#define CURSOR      MMIO32(0x1000000cu)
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
