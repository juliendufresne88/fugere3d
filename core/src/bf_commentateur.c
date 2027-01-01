#include "bf_commentateur.h"
#include "blocfugeur.h"

#include <string.h>

static const char *k_ligne1[] = {
    "Une ligne. Le chantier avance, doucement mais sûrement.",
    "Hop, une rangée de partie. On continue, la gang.",
    "C'est pas un palace, mais c'est une ligne propre.",
    "Marcotte a vu ça. Il a rien dit, mais il a vu.",
    "Une ligne de plus. Le chantier dit merci, tout bas."
};
static const char *k_ligne1_j[] = {
    "Une ligne, tabarouette, on lâche pas la pelle.",
    "C't'une p'tite ligne, mais c'est notre p'tite ligne.",
    "Envoye donc, une rangée dans face de Marcotte.",
    "Le puits a roté une ligne. On reprend notre souffle.",
    "Une p'tite ligne, crime, on est encore en business."
};

static const char *k_ligne2[] = {
    "Deux lignes d'un coup. Les assurances commencent à suer.",
    "Double pelletée. Le contremaître hoche la tête.",
    "Deux d'un coup. Vanier serait fier, en tout cas Hugo.",
    "Ça dérape plus: deux lignes, propre comme un plancher de shop."
};
static const char *k_ligne2_j[] = {
    "Deux lignes, crime, t'es en feu mon homme.",
    "Double, pis pas à peu près. La pile a baissé les oreilles.",
    "Deux d'un coup, c'est pas de la petite bière.",
    "Envoye, deux rangées. Marcotte creuse, nous on remplit pas.",
    "Deux lignes, tabarouette, ça sent la bonne shop."
};

static const char *k_ligne3[] = {
    "Trois lignes. Le puits respire, le chantier aussi.",
    "Triple. Owen va fermer un dossier de fierté.",
    "Trois d'un coup. Sam a dû sentir le gaz de joie.",
    "Belle ouvrage: trois lignes, pis le moral remonte.",
    "Trois lignes. Même Marcotte aurait hoché du casque."
};
static const char *k_ligne3_j[] = {
    "Trois lignes, bout d'ciarge de joie, c'est malade.",
    "Triple, la gang. Le chantier tremble de bonheur.",
    "Trois d'un coup. Hélène peut garder sa tourtière au chaud.",
    "C't'un triple de bûcheron, pas de jaloux."
};

static const char *k_quad[] = {
    "Quatre lignes. Milou hurle, le voisinage aussi.",
    "Quadruple de bûcheron. Les assurances paient toujours pas.",
    "Quatre d'un coup. Le chantier vient de changer de ton.",
    "La barre a fait le ménage. Quatre lignes, net et clair.",
    "Quatre d'un coup. Le voisinage a compris le message."
};
static const char *k_quad_j[] = {
    "QUATRE LIGNES, ENVOYE DONC, MILOU EST PLUS CAPABLE.",
    "Quadruple, crime que c'est beau. Joual en feu dans le puits.",
    "Quatre d'un coup. Marcotte peut aller se rhabiller.",
    "Le puits a craché quatre rangées. On est plus en business.",
    "QUATRE, CRIME. C'est un vrai quadruple de shop, la gang."
};

static const char *k_combo[] = {
    "Combo. Les lignes s'enchaînent, le chantier s'emballe.",
    "Encore une coupe. La série tient, lâche pas.",
    "Combo de coffrage. Le rythme est bon, continue.",
    "Ça s'empile plus, ça se vide. Belle série.",
    "Combo. Les coupes s'enchaînent comme une bonne journée."
};
static const char *k_combo_j[] = {
    "Combo, crime, t'arrêtes plus. Le puits a peur.",
    "Série en feu. Joual, sueur, pis des lignes qui partent.",
    "Encore. Encore. Le commentateur a plus de salive.",
    "Combo de chantier. On dirait que Marcotte a perdu sa pelle.",
    "Combo, envoyé. Le puits sait plus où donner de la tête."
};

static const char *k_niveau[] = {
    "Niveau suivant. Owen ferme le dossier: beau travail.",
    "Palier monte. La gravité se fâche, reste calme.",
    "Nouveau niveau. Le chantier change de cadence.",
    "On monte d'un cran. Les blocs tombent plus vite, toi aussi tu suis.",
    "Palier neuf. Les blocs ont pris un café trop fort."
};
static const char *k_niveau_j[] = {
    "Niveau plus haut, crime. Accroche-toi au casque.",
    "Owen a signé. Prochain palier, mes enfants, en joual.",
    "Ça accélère. Si tu paniques, Hélène a encore de la tourtière.",
    "Palier suivant. Le chantier est plus rough, toi aussi."
};

static const char *k_danger[] = {
    "Pile en danger. Marcotte a creusé trop creux.",
    "Ça monte haut. Une erreur, pis les assurances rient.",
    "Attention, le plafond approche. Respire, place la pièce.",
    "Le puits étouffe. Faut une ligne, là, maintenant.",
    "Presque game over. Une ligne, pis on respire encore."
};
static const char *k_danger_j[] = {
    "C'est plein jusqu'au casque, crime, bouge-toi.",
    "Marcotte a creusé trop creux, pis la pile touche le ciel.",
    "Danger, danger. Si ça déborde, Hélène arrive avec la fourchette.",
    "Le puits va péter. Une ligne, s'il vous plaît, une p'tite ligne.",
    "C'est presque fini, crime. Place la pièce, là, là."
};

static const char *k_record[] = {
    "Record battu. La shop a un nouveau champion.",
    "Nouveau record. Les assurances vont devoir rappeler.",
    "Tu viens de dépasser l'ancien score. Continue, c'est vivant.",
    "Record de chantier. Owen va le noter dans le dossier.",
    "Record battu. Le tableau de la shop a un nouveau nom."
};
static const char *k_record_j[] = {
    "RECORD, CRIME. T'as pété le plafond de la shop.",
    "Nouveau record en joual. Marcotte peut aller se cacher.",
    "T'as battu le score. Le chantier lève son casque.",
    "Record. Hélène sort le dessert avant même la défaite.",
    "T'as pété le record, crime. Owen va manquer d'encre."
};

static const char *k_fin[] = {
    "Partie finie. Les blocs ont eu le dernier mot.",
    "Fin de chantier pour cette ronde. On ramasse, on recommence.",
    "La pile a gagné. Hélène arrive, les p'tits plats sont chauds.",
    "C'est terminé. Pas grave: le suivi d'Owen continue.",
    "Défaite, correct. Hélène a déjà mis la table."
};
static const char *k_fin_j[] = {
    "C'est fini, crime. La pile nous a eus.",
    "Game over en joual. Mange un peu, on reprend le chantier.",
    "Les assurances rient. Nous autres, on rit moins, mais on revient.",
    "Fin de la run. Marcotte a creusé, nous on a trop rempli.",
    "On a perdu, mais le dessert est encore gagnant."
};

static const char *k_joual[] = {
    "Commentateur de chantier: mode joual en feu.",
    "Le micro du chantier passe en joual. Accroche-toi.",
    "Joual en feu. Les répliques vont être plus rough.",
    "Code du chantier accepté. Le commentateur lâche son fou."
};
static const char *k_joual_off[] = {
    "Commentateur de chantier: retour au ton de shop.",
    "Mode joual coupé. On reste Québécois, juste moins fort.",
    "Le micro se calme. Les blocs, eux, se calment pas.",
    "Fin du joual en feu. Le chantier reprend son souffle."
};

#define BF_TAB_N(t) ((int)(sizeof(t) / sizeof((t)[0])))

static const char **pick_tab(int kind, int joual, int *n) {
    switch (kind) {
    case BF_COM_LIGNE1:
        *n = joual ? BF_TAB_N(k_ligne1_j) : BF_TAB_N(k_ligne1);
        return joual ? k_ligne1_j : k_ligne1;
    case BF_COM_LIGNE2:
        *n = joual ? BF_TAB_N(k_ligne2_j) : BF_TAB_N(k_ligne2);
        return joual ? k_ligne2_j : k_ligne2;
    case BF_COM_LIGNE3:
        *n = joual ? BF_TAB_N(k_ligne3_j) : BF_TAB_N(k_ligne3);
        return joual ? k_ligne3_j : k_ligne3;
    case BF_COM_QUADRUPLE:
        *n = joual ? BF_TAB_N(k_quad_j) : BF_TAB_N(k_quad);
        return joual ? k_quad_j : k_quad;
    case BF_COM_COMBO:
        *n = joual ? BF_TAB_N(k_combo_j) : BF_TAB_N(k_combo);
        return joual ? k_combo_j : k_combo;
    case BF_COM_NIVEAU:
        *n = joual ? BF_TAB_N(k_niveau_j) : BF_TAB_N(k_niveau);
        return joual ? k_niveau_j : k_niveau;
    case BF_COM_DANGER:
        *n = joual ? BF_TAB_N(k_danger_j) : BF_TAB_N(k_danger);
        return joual ? k_danger_j : k_danger;
    case BF_COM_RECORD:
        *n = joual ? BF_TAB_N(k_record_j) : BF_TAB_N(k_record);
        return joual ? k_record_j : k_record;
    case BF_COM_FIN:
        *n = joual ? BF_TAB_N(k_fin_j) : BF_TAB_N(k_fin);
        return joual ? k_fin_j : k_fin;
    case BF_COM_JOUAL:
        *n = joual ? BF_TAB_N(k_joual) : BF_TAB_N(k_joual_off);
        return joual ? k_joual : k_joual_off;
    default:
        *n = 0;
        return 0;
    }
}

int bf_com_ligne_count(int kind, int joual) {
    int n = 0;
    const char **tab = pick_tab(kind, joual ? 1 : 0, &n);
    return tab ? n : 0;
}

const char *bf_com_ligne(int kind, int joual, int index) {
    int n = 0;
    const char **tab = pick_tab(kind, joual ? 1 : 0, &n);
    if (!tab || index < 0 || index >= n) return "";
    return tab[index];
}

void bf_com_reset(BfCommentateur *c) {
    if (!c) return;
    memset(c, 0, sizeof(*c));
    c->text = "";
}

void bf_com_session(BfCommentateur *c, int best) {
    int joual;
    if (!c) return;
    joual = c->joual;
    bf_com_reset(c);
    c->joual = joual;
    c->best_ref = best;
}

void bf_com_set_joual(BfCommentateur *c, int on) {
    if (!c) return;
    c->joual = on ? 1 : 0;
}

int bf_com_joual(const BfCommentateur *c) {
    return (c && c->joual) ? 1 : 0;
}

void bf_com_tick(BfCommentateur *c, float dt) {
    if (!c) return;
    if (dt < 0) dt = 0;
    if (dt > 0.25f) dt = 0.25f;
    if (c->cooldown > 0) {
        c->cooldown -= dt;
        if (c->cooldown < 0) c->cooldown = 0;
    }
    if (c->life > 0) {
        c->life -= dt;
        if (c->life <= 0) {
            c->life = 0;
            c->text = "";
        }
    }
    if (c->danger_hold > 0) {
        c->danger_hold -= dt;
        if (c->danger_hold < 0) c->danger_hold = 0;
    }
}

static int urgent(int kind) {
    return kind == BF_COM_QUADRUPLE || kind == BF_COM_RECORD || kind == BF_COM_FIN || kind == BF_COM_JOUAL;
}

static int speak(BfCommentateur *c, int kind) {
    int n = 0, idx;
    const char **tab;
    if (!c || kind <= BF_COM_NONE || kind >= BF_COM_KIND_COUNT) return 0;
    if (c->cooldown > 0 && !urgent(kind)) return 0;
    tab = pick_tab(kind, c->joual, &n);
    if (!tab || n <= 0) return 0;
    idx = c->rot[kind] % n;
    c->rot[kind] = (idx + 1) % n;
    c->text = tab[idx];
    c->life = BF_COM_LIFE_SEC;
    c->cooldown = urgent(kind) ? (BF_COM_COOLDOWN_SEC * 0.45f) : BF_COM_COOLDOWN_SEC;
    c->last_kind = kind;
    c->serial++;
    return 1;
}

int bf_com_event(BfCommentateur *c, int evt, int a, int score, int best, int level, int lines) {
    int spoke = 0;
    (void)level;
    (void)lines;
    if (!c) return 0;
    if (evt == BF_EVT_CLEAR) {
        int n = a;
        if (n < 1) n = 1;
        if (n > 4) n = 4;
        c->pending_lock = 0;
        c->streak++;
        if (n >= 4) spoke = speak(c, BF_COM_QUADRUPLE);
        else if (c->streak >= 2) spoke = speak(c, BF_COM_COMBO);
        else if (n == 3) spoke = speak(c, BF_COM_LIGNE3);
        else if (n == 2) spoke = speak(c, BF_COM_LIGNE2);
        else spoke = speak(c, BF_COM_LIGNE1);
        if (c->best_ref > 0 && score > c->best_ref && !c->record_latch) {
            c->record_latch = 1;
            if (!spoke && speak(c, BF_COM_RECORD)) spoke = 1;
        }
        (void)best;
        return spoke;
    }
    if (evt == BF_EVT_LOCK) {
        if (c->pending_lock) c->streak = 0;
        c->pending_lock = 1;
        return 0;
    }
    if (evt == BF_EVT_LEVEL) return speak(c, BF_COM_NIVEAU);
    if (evt == BF_EVT_GAMEOVER) {
        c->streak = 0;
        /* Même règle que le titre : record de départ > 0 et score au-dessus. */
        if (c->best_ref > 0 && score > c->best_ref)
            return speak(c, BF_COM_RECORD);
        return speak(c, BF_COM_FIN);
    }
    return 0;
}

int bf_com_annonce_joual(BfCommentateur *c) {
    if (!c) return 0;
    return speak(c, BF_COM_JOUAL);
}

int bf_com_pulse(BfCommentateur *c, int stack_high, int score, int best, int phase_play) {
    int spoke = 0;
    if (!c) return 0;
    if (!phase_play) {
        c->danger_latch = 0;
        return 0;
    }
    if (stack_high) {
        if (!c->danger_latch && c->danger_hold <= 0) {
            c->danger_latch = 1;
            c->danger_hold = BF_COM_DANGER_HOLD_SEC;
            spoke = speak(c, BF_COM_DANGER);
        }
    } else {
        c->danger_latch = 0;
    }
    if (c->best_ref > 0 && score > c->best_ref && !c->record_latch) {
        c->record_latch = 1;
        if (speak(c, BF_COM_RECORD)) spoke = 1;
    }
    (void)best;
    return spoke;
}

const char *bf_com_texte(const BfCommentateur *c) {
    if (!c || !c->text) return "";
    return c->text;
}

float bf_com_vie(const BfCommentateur *c) {
    return c ? c->life : 0;
}

uint32_t bf_com_serial(const BfCommentateur *c) {
    return c ? c->serial : 0;
}

int bf_com_kind(const BfCommentateur *c) {
    return c ? c->last_kind : 0;
}
