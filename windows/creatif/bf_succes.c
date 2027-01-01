#include "bf_succes.h"
#include "blocfugeur.h"
#include "bf_fs_utf8.h"

#include <stdio.h>
#include <string.h>

static const char *k_nom[BF_SUC_COUNT + 1] = {
    "",
    "Premiere pelletée",
    "Quadruple de bûcheron",
    "Chaine de coffrage",
    "Contremaitre",
    "Roi du chantier",
    "Marcotte a creuse trop creux",
    "Survivant de la tempete",
    "Record de la shop",
    "Les assurances paient pas",
    "Tourtiere d'Hélène",
    "Joual en feu",
    "Cent lignes de coffrage",
    "Dossier ferme par Owen",
    "Parti trop vite",
    "Double de shop",
    "Triple honnête",
    "Cinquante rangées",
    "Mille dans la poche",
    "Deux fois quatre",
    "Série de cinq",
    "Vingt coffrages posés",
    "Palier trois",
    "Dix lignes quand même",
    "Deux mille piasses"
};

static const char *k_desc[BF_SUC_COUNT + 1] = {
    "",
    "Efface ta premiere ligne sur le chantier.",
    "Fais partir quatre lignes d'un seul coup.",
    "Enchaine trois coupes de lignes sans pause.",
    "Atteins le niveau 5 pendant une partie.",
    "Atteins le niveau 10: le chantier t'appartient.",
    "Laisse la pile monter jusqu'a la zone rouge.",
    "Sors de la zone rouge sans perdre la partie.",
    "Bats le record deja inscrit dans la shop.",
    "Termine une partie: les assurances paient toujours pas.",
    "Perds avec au moins 500 points. Hélène sort la tourtiere.",
    "Tape FUGERE ou JOUAL pour allumer le joual en feu.",
    "Efface 100 lignes dans une seule partie.",
    "Fais monter le niveau: Owen ferme le dossier.",
    "Lance une partie au niveau de depart 9.",
    "Fais partir deux lignes d'un seul coup.",
    "Fais partir trois lignes d'un seul coup.",
    "Efface 50 lignes dans une seule partie.",
    "Atteins 1000 points pendant une partie.",
    "Fais deux quadruples dans la même partie.",
    "Enchaîne cinq coupes de lignes sans pause.",
    "Pose vingt pièces dans une seule partie.",
    "Atteins le niveau 3 pendant une partie.",
    "Termine avec au moins 10 lignes au compteur.",
    "Atteins 2000 points pendant une partie."
};

static int valid_id(int id) {
    return id >= 1 && id <= BF_SUC_COUNT;
}

void bf_succes_clear(BfSucces *s) {
    if (!s) return;
    memset(s, 0, sizeof(*s));
}

void bf_succes_session(BfSucces *s, int best, int start_level) {
    uint32_t bits;
    int dirty;
    if (!s) return;
    bits = s->bits;
    dirty = s->dirty;
    memset(s, 0, sizeof(*s));
    s->bits = bits;
    s->dirty = dirty;
    s->best_ref = best;
    s->start_level = start_level;
}

int bf_succes_count(void) {
    return BF_SUC_COUNT;
}

const char *bf_succes_nom(int id) {
    if (!valid_id(id)) return "";
    return k_nom[id];
}

const char *bf_succes_desc(int id) {
    if (!valid_id(id)) return "";
    return k_desc[id];
}

int bf_succes_debloque(const BfSucces *s, int id) {
    if (!s || !valid_id(id)) return 0;
    return (s->bits & (1u << (id - 1))) ? 1 : 0;
}

int bf_succes_nb(const BfSucces *s) {
    int i, n = 0;
    if (!s) return 0;
    for (i = 1; i <= BF_SUC_COUNT; i++)
        if (bf_succes_debloque(s, i)) n++;
    return n;
}

static void push_toast(BfSucces *s, int id) {
    if (s->toast_n < BF_SUC_TOAST_CAP) s->toast[s->toast_n++] = id;
}

int bf_succes_unlock(BfSucces *s, int id) {
    if (!s || !valid_id(id)) return 0;
    if (bf_succes_debloque(s, id)) return 0;
    s->bits |= (1u << (id - 1));
    s->dirty = 1;
    push_toast(s, id);
    return 1;
}

int bf_succes_event(BfSucces *s, int evt, int a, int score, int best, int level, int lines) {
    int last = 0;
    if (!s) return 0;
    if (evt == BF_EVT_CLEAR) {
        int n = a;
        if (n < 1) n = 1;
        s->pending_lock = 0;
        s->streak++;
        if (bf_succes_unlock(s, BF_SUC_PREMIERE)) last = BF_SUC_PREMIERE;
        if (n >= 2 && bf_succes_unlock(s, BF_SUC_DOUBLE)) last = BF_SUC_DOUBLE;
        if (n >= 3 && bf_succes_unlock(s, BF_SUC_TRIPLE)) last = BF_SUC_TRIPLE;
        if (n >= 4 && bf_succes_unlock(s, BF_SUC_QUADRUPLE)) last = BF_SUC_QUADRUPLE;
        if (n >= 4) {
            s->quad_n++;
            if (s->quad_n >= 2 && bf_succes_unlock(s, BF_SUC_DEUX_QUAD)) last = BF_SUC_DEUX_QUAD;
        }
        if (s->streak >= 3 && bf_succes_unlock(s, BF_SUC_COMBO)) last = BF_SUC_COMBO;
        if (s->streak >= 5 && bf_succes_unlock(s, BF_SUC_SERIE5)) last = BF_SUC_SERIE5;
        if (lines >= 50 && bf_succes_unlock(s, BF_SUC_CINQUANTE)) last = BF_SUC_CINQUANTE;
        if (lines >= 100 && bf_succes_unlock(s, BF_SUC_CENT_LIGNES)) last = BF_SUC_CENT_LIGNES;
        if (score >= 1000 && bf_succes_unlock(s, BF_SUC_MILLE)) last = BF_SUC_MILLE;
        if (score >= 2000 && bf_succes_unlock(s, BF_SUC_DEUX_MILLE)) last = BF_SUC_DEUX_MILLE;
        if (s->best_ref > 0 && score > s->best_ref && bf_succes_unlock(s, BF_SUC_RECORD)) last = BF_SUC_RECORD;
        (void)best;
        return last;
    }
    if (evt == BF_EVT_LOCK) {
        if (s->pending_lock) s->streak = 0;
        s->pending_lock = 1;
        s->lock_n++;
        if (s->lock_n >= 20 && bf_succes_unlock(s, BF_SUC_VINGT)) last = BF_SUC_VINGT;
        return last;
    }
    if (evt == BF_EVT_LEVEL) {
        if (bf_succes_unlock(s, BF_SUC_OWEN)) last = BF_SUC_OWEN;
        if (level >= 3 && bf_succes_unlock(s, BF_SUC_PALIER3)) last = BF_SUC_PALIER3;
        if (level >= 5 && bf_succes_unlock(s, BF_SUC_CONTREMAITRE)) last = BF_SUC_CONTREMAITRE;
        if (level >= 10 && bf_succes_unlock(s, BF_SUC_ROI)) last = BF_SUC_ROI;
        return last;
    }
    if (evt == BF_EVT_GAMEOVER) {
        s->streak = 0;
        if (bf_succes_unlock(s, BF_SUC_ASSURANCES)) last = BF_SUC_ASSURANCES;
        if (score >= 500 && bf_succes_unlock(s, BF_SUC_TOURTIERE)) last = BF_SUC_TOURTIERE;
        if (score >= 1000 && bf_succes_unlock(s, BF_SUC_MILLE)) last = BF_SUC_MILLE;
        if (score >= 2000 && bf_succes_unlock(s, BF_SUC_DEUX_MILLE)) last = BF_SUC_DEUX_MILLE;
        if (s->best_ref > 0 && score > s->best_ref && bf_succes_unlock(s, BF_SUC_RECORD)) last = BF_SUC_RECORD;
        if (lines >= 10 && bf_succes_unlock(s, BF_SUC_DIX_LIGNES)) last = BF_SUC_DIX_LIGNES;
        if (lines >= 50 && bf_succes_unlock(s, BF_SUC_CINQUANTE)) last = BF_SUC_CINQUANTE;
        if (lines >= 100 && bf_succes_unlock(s, BF_SUC_CENT_LIGNES)) last = BF_SUC_CENT_LIGNES;
        return last;
    }
    /* BF_EVT_HARDDROP et BF_EVT_HOLD ne sont plus émis par game.c. */
    return 0;
}

int bf_succes_pulse(BfSucces *s, int stack_high, int score, int best, int level, int lines, int phase_play) {
    int last = 0;
    if (!s) return 0;
    if (s->start_level >= 9 && phase_play && bf_succes_unlock(s, BF_SUC_DEPART)) last = BF_SUC_DEPART;
    if (!phase_play) return last;
    if (stack_high) {
        s->was_high = 1;
        if (bf_succes_unlock(s, BF_SUC_MARCOTTE)) last = BF_SUC_MARCOTTE;
    } else if (s->was_high && !s->recovered) {
        s->recovered = 1;
        if (bf_succes_unlock(s, BF_SUC_SURVIVANT)) last = BF_SUC_SURVIVANT;
    }
    if (level >= 3 && bf_succes_unlock(s, BF_SUC_PALIER3)) last = BF_SUC_PALIER3;
    if (level >= 5 && bf_succes_unlock(s, BF_SUC_CONTREMAITRE)) last = BF_SUC_CONTREMAITRE;
    if (level >= 10 && bf_succes_unlock(s, BF_SUC_ROI)) last = BF_SUC_ROI;
    if (score >= 1000 && bf_succes_unlock(s, BF_SUC_MILLE)) last = BF_SUC_MILLE;
    if (score >= 2000 && bf_succes_unlock(s, BF_SUC_DEUX_MILLE)) last = BF_SUC_DEUX_MILLE;
    if (lines >= 50 && bf_succes_unlock(s, BF_SUC_CINQUANTE)) last = BF_SUC_CINQUANTE;
    if (lines >= 100 && bf_succes_unlock(s, BF_SUC_CENT_LIGNES)) last = BF_SUC_CENT_LIGNES;
    if (s->best_ref > 0 && score > s->best_ref && bf_succes_unlock(s, BF_SUC_RECORD)) last = BF_SUC_RECORD;
    (void)best;
    return last;
}

int bf_succes_take_toast(BfSucces *s) {
    int id, i;
    if (!s || s->toast_n <= 0) return 0;
    id = s->toast[0];
    for (i = 1; i < s->toast_n; i++) s->toast[i - 1] = s->toast[i];
    s->toast_n--;
    return id;
}

int bf_succes_dirty(const BfSucces *s) {
    return (s && s->dirty) ? 1 : 0;
}

void bf_succes_clear_dirty(BfSucces *s) {
    if (s) s->dirty = 0;
}

int bf_succes_load(const char *path, BfSucces *s) {
    FILE *f;
    char key[32];
    unsigned val;
    uint32_t bits;
    if (!s) return 0;
    bits = 0;
    if (!path) return 0;
    f = bf_fopen_utf8(path, "r");
    if (!f) return 0;
    while (fscanf(f, "%31s %u", key, &val) == 2) {
        if (!strcmp(key, "bits")) bits = (uint32_t)val;
        else if (!strcmp(key, "succes") && val >= 1 && val <= (unsigned)BF_SUC_COUNT)
            bits |= (1u << (val - 1));
    }
    fclose(f);
    s->bits = bits;
    s->dirty = 0;
    return 1;
}

int bf_succes_save(const char *path, const BfSucces *s) {
    FILE *f;
    int i;
    if (!path || !s) return 0;
    f = bf_fopen_utf8(path, "w");
    if (!f) return 0;
    fprintf(f, "bits %u\n", (unsigned)s->bits);
    for (i = 1; i <= BF_SUC_COUNT; i++) {
        if (bf_succes_debloque(s, i)) fprintf(f, "succes %d\n", i);
    }
    fclose(f);
    return 1;
}
