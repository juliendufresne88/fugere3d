/* Le cœur de main choisit déjà les index avec les compteurs QC.
   Windows affiche le texte QC correspondant, pour que la voix
   {personnage}_{intro|quip|over}_{index} soit la même que sur Mac. */
#include "speech_qc_win.h"
#include "textes_qc.h"

#include <string.h>

static uint32_t g_serial = 0xffffffffu;
static int g_who, g_kind, g_index;
static char g_texte[512];

void bf_win_speech_qc_tick(BfGame *game) {
    BfView v;
    int n, idx;
    const char *s;
    if (!game) return;
    memset(&v, 0, sizeof(v));
    bf_view(game, &v);
    if (v.speech_serial == g_serial) return;
    g_serial = v.speech_serial;
    g_who = v.speech_who;
    g_kind = v.speech_kind;
    g_index = v.speech_index;
    g_texte[0] = 0;
    if (g_who <= 0) return;

    if (v.phase == BF_PHASE_INTRO || g_kind == BF_SPEECH_INTRO) {
        g_kind = BF_SPEECH_INTRO;
        g_who = v.intro_character ? v.intro_character : g_who;
        n = bf_win_qc_intro_lines(g_who);
        idx = v.intro_line;
        if (idx < 0) idx = 0;
        if (n > 0 && idx >= n) idx = n - 1;
        g_index = idx;
    } else if (g_kind == BF_SPEECH_QUIP) {
        n = bf_win_qc_quip_count(g_who);
        idx = v.speech_index;
        if (idx < 0) idx = 0;
        if (n > 0 && idx >= n) idx = n - 1;
        g_index = idx;
    }

    s = bf_win_qc_speech(g_who, g_kind, g_index);
    if (s && s[0]) {
        strncpy(g_texte, s, sizeof(g_texte) - 1);
        g_texte[sizeof(g_texte) - 1] = 0;
    } else if (v.speech_text) {
        strncpy(g_texte, v.speech_text, sizeof(g_texte) - 1);
        g_texte[sizeof(g_texte) - 1] = 0;
    }
}

int bf_win_speech_qc_who(void) { return g_who; }
int bf_win_speech_qc_kind(void) { return g_kind; }
int bf_win_speech_qc_index(void) { return g_index; }
const char *bf_win_speech_qc_texte(void) { return g_texte; }
