#ifndef BF_LINUX_SECRET_H
#define BF_LINUX_SECRET_H

/* Secret : 5 clics souris consécutifs sur VOIX ou sur MUSIQUE. */
#define BF_SECRET_CLICKS 5
#define BF_SECRET_GAP 0.8

typedef struct BfLinuxSecret {
    int count;
    int hit;          /* BF_HIT_VOICE ou BF_HIT_MUSIC */
    double last;
    int voice_before;
    int music_before;
} BfLinuxSecret;

void bf_secret_reset(BfLinuxSecret *s);
/* 1 = série complète. Restaurer alors voix/musique à l'état d'avant la série. */
int bf_secret_click(BfLinuxSecret *s, int hit, double now, int voice_on, int music_on);
void bf_secret_break(BfLinuxSecret *s);

#endif
