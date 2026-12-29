#include "arcade.h"

#include <string.h>

int main(int argc, char **argv) {
    int game = BF_ARCADE_PONG;
    if (argc > 0 && argv[0]) {
        if (strstr(argv[0], "nibbles")) game = BF_ARCADE_NIBBLES;
        else if (strstr(argv[0], "gilligan") || strstr(argv[0], "tetris")) game = BF_ARCADE_GILLIGAN;
        else if (strstr(argv[0], "pong")) game = BF_ARCADE_PONG;
    }
    if (argc > 1 && !strcmp(argv[1], "--nibbles")) game = BF_ARCADE_NIBBLES;
    if (argc > 1 && !strcmp(argv[1], "--gilligan")) game = BF_ARCADE_GILLIGAN;
    if (argc > 1 && !strcmp(argv[1], "--pong")) game = BF_ARCADE_PONG;
    return bf_arcade_run_standalone(game, argc, argv);
}
