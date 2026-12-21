#ifndef GENESIS_CONSOLE_H
#define GENESIS_CONSOLE_H
#include <stdint.h>

void console_clear(void);
void console_put(char c);
void console_print(const char *s);
void console_uint(uint32_t value);
void console_readline(char *line, unsigned capacity);
#endif
