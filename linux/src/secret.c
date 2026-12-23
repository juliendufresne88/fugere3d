#include "secret.h"
#include "blocfugeur.h"

void bf_secret_reset(BfLinuxSecret *s) {
    if (!s) return;
    s->count = 0;
    s->hit = 0;
    s->last = -1000.0;
    s->voice_before = 1;
    s->music_before = 1;
}

int bf_secret_click(BfLinuxSecret *s, int hit, double now, int voice_on, int music_on) {
    if (!s) return 0;
    if (hit != BF_HIT_VOICE && hit != BF_HIT_MUSIC) {
        bf_secret_break(s);
        return 0;
    }
    if (s->count > 0 && (hit != s->hit || now - s->last > BF_SECRET_GAP))
        s->count = 0;
    if (s->count == 0) {
        s->hit = hit;
        s->voice_before = voice_on;
        s->music_before = music_on;
    }
    s->count++;
    s->last = now;
    if (s->count >= BF_SECRET_CLICKS) {
        s->count = 0;
        return 1;
    }
    return 0;
}

void bf_secret_break(BfLinuxSecret *s) {
    if (!s) return;
    s->count = 0;
    s->hit = 0;
}
