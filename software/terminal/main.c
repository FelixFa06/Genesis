#include "board.h"
#include "console.h"
#include "scene.h"

static int equal(const char *a, const char *b) {
    while (*a && *a == *b) { ++a; ++b; }
    return *a == *b;
}

static char *skip_spaces(char *p) {
    while (*p == ' ') ++p;
    return p;
}

// A bounded decimal parser for small inputs. Reject before overflow.
static int number(const char *s, unsigned limit) {
    unsigned n = 0;
    if (!*s) return -1;
    while (*s) {
        if (*s < '0' || *s > '9') return -1;
        n = n * 10 + (unsigned)(*s++ - '0');
        if (n > limit) return -1;
    }
    return (int)n;
}

static void fib(const char *arg) {
    int n = number(arg, 47);
    if (n < 0) {
        console_print("Usage: fib n (0..47)\n");
        return;
    }
    uint32_t a = 0, b = 1;
    for (int i = 1; i < n; ++i) {
        uint32_t sum = a + b;
        a = b;
        b = sum;
    }
    console_uint(n ? b : 0);
    console_put('\n');
}

static void print_axis(int value) {
    if (value < 0) console_put('-');
    console_uint(value < 0 ? -value : value);
}

static void tilt(void) {
    uint32_t sample = ACCEL_SAMPLE;
    if (!(sample & ACCEL_VALID)) {
        console_print(sample & ACCEL_FAULT ? "fault\n" : "waiting\n");
        return;
    }
    console_print("X=");
    print_axis(ACCEL_X(sample));
    console_print(" Y=");
    print_axis(ACCEL_Y(sample));
    console_print(" Z=");
    print_axis(ACCEL_Z(sample));
    console_print(" seq=");
    console_uint(ACCEL_SEQ(sample));
    console_put('\n');
}

static void seed_game(void) {
    // Time of entry selects one of 32 soil plots.
    const int target = (int)(UPTIME_MS % 32) + 1;
    char guess[16];
    console_print("Find the seed in plots 1..32. Type quit to leave.\n");
    for (unsigned tries = 1; tries <= 6;) {
        console_print("plot> ");
        console_readline(guess, sizeof guess);
        if (equal(guess, "quit")) return;
        int n = number(guess, 32);
        if (n < 1) {
            console_print("Choose 1..32.\n");
            continue;
        }
        if (n == target) {
            console_print("A sprout! Tries: ");
            console_uint(tries);
            console_put('\n');
            return;
        }
        console_print(n < target ? "Higher\n" : "Lower\n");
        ++tries;
    }
    console_print("Seed was in plot ");
    console_uint(target);
    console_put('\n');
}

static void execute(char *line) {
    char *cmd = skip_spaces(line);
    if (!*cmd) return;
    char *arg = cmd;
    while (*arg && *arg != ' ') ++arg;
    if (*arg) *arg++ = 0;
    arg = skip_spaces(arg);
    char *end = arg;
    while (*end) ++end;
    while (end > arg && end[-1] == ' ') *--end = 0;

    if (equal(cmd, "hello")) console_print("Hello World!\n");
    else if (equal(cmd, "goat")) console_print("Messi\n");
    else if (equal(cmd, "time")) {
        console_uint(UPTIME_MS);
        console_print(" ms\n");
    } else if (equal(cmd, "fib")) fib(arg);
    else if (equal(cmd, "clear")) console_clear();
    else if (equal(cmd, "echo")) {
        console_print(arg);
        console_put('\n');
    } else if (equal(cmd, "game")) seed_game();
    else if (equal(cmd, "demo")) show_landscape();
    else if (equal(cmd, "create")) show_words(*arg ? arg : "Hello World!");
    else if (equal(cmd, "world")) show_world(arg, 0);
    else if (equal(cmd, "genesis")) show_world(arg, 1);
    else if (equal(cmd, "god")) show_creator();
    else if (equal(cmd, "tilt")) tilt();
    else if (equal(cmd, "help")) {
        console_print("hello\n"
                      "time\n"
                      "fib n\n"
                      "echo text\n"
                      "clear\n"
                      "game\n"
                      "demo\n"
                      "create [text]\n"
                      "world [text]   genesis [text]   god\n"
                      "tilt\n"
                      "help\n");
    } else console_print("Unknown Command\n");
}

int main(void) {
    char line[128];
    console_clear();
    ROW_BASE = ROW_TITLE;
    console_print("GENESIS   /   RV32I   /   25 MHz   /   v1.2.0\n");
    console_print("Try genesis for the show, god to create, or help.\n\n");
    for (;;) {
        console_print("genesis> ");
        console_readline(line, sizeof line);
        execute(line);
    }
}
