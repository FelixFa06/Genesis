#include "board.h"
#include "console.h"

static unsigned row, column, base;

static unsigned offset(unsigned y) {
    return ((base + y) % RING_ROWS) * COLS;
}

static void cursor(void) {
    CURSOR = offset(row) + column;
}

void console_clear(void) {
    row = column = base = 0;
    ROW_BASE = 0;
    for (unsigned i = 0; i < RING_ROWS * COLS; ++i)
        TEXT[i] = ' ';
    cursor();
}

static void newline(void) {
    column = 0;
    if (row + 1 < ROWS) {
        ++row;
        return;
    }
    // Clear only the incoming row before making it visible.
    unsigned next = offset(ROWS);
    for (unsigned x = 0; x < COLS; ++x)
        TEXT[next + x] = ' ';
    base = (base + 1) % RING_ROWS;
    ROW_BASE = base;
}

void console_put(char c) {
    if (c == '\n') {
        newline();
    } else {
        TEXT[offset(row) + column] = (uint8_t)c;
        if (++column == COLS)
            newline();
    }
}

void console_print(const char *s) {
    while (*s) console_put(*s++);
}

void console_uint(uint32_t value) {
    char digits[10];
    unsigned n = 0;
    do {
        digits[n++] = (char)('0' + value % 10);
        value /= 10;
    } while (value);
    while (n) console_put(digits[--n]);
}

void console_readline(char *line, unsigned capacity) {
    unsigned len = 0;
    for (;;) {
        cursor();
        char c = key_read();
        if (c == '\r' || c == '\n') {
            line[len] = 0;
            newline();
            return;
        }
        if (c == '\b' || c == 127) {
            if (len) {
                --len;
                if (!column) {
                    --row;
                    column = COLS;
                }
                TEXT[offset(row) + --column] = ' ';
            }
        } else if (c >= ' ' && c <= '~' && len + 1 < capacity) {
            line[len++] = c;
            console_put(c);
        }
    }
}
