/* Copie des bios, répliques, slogans et fins de partie de
   cursor/creatif-qc-commentateur-3502 (core/src/strings.c).
   Préfixe bf_win_qc_ : pas de collision avec blocfugeur.dll. */
#include "textes_qc.h"
#include "speech_qc_win.h"

const BfCharBio *bf_win_qc_bio(int who) {
    static const BfCharBio hugo = {
        "Hugo Poudy", "POUDY", "",
        {
            "Je vis à Vanier avec mon jumeau Sam le Toucan Fugeur, alias Julien.",
            "Je suis informaticien pour une grosse boîte d'avocats.",
            "Je veux Laurie dans le portrait, elle est hyper violente, la tarte part avant la phrase.",
            "Je lui jase à dix mètres avec un casque."
        },
        4
    };
    static const BfCharBio maxime = {
        "Maxime Fugeur", "MAXIME", "",
        {
            "Je vape, pis je pense à ma Honda Prelude noire sport.",
            "Elle gronde, elle a de l'allure, pis le nuage fait.",
            "C'est ça ma vie.",
            ""
        },
        3
    };
    static const BfCharBio sam = {
        "Sam le Toucan Fugeur, alias Julien",
        "Sam le Toucan Fugeur, alias Julien", "",
        {
            "Jumeau d'Hugo Poudy, on vit à Vanier.",
            "J'ai eu du gaz dans l'œil au poste.",
            "Depuis, un toucan me sort de la tête.",
            ""
        },
        3
    };
    static const BfCharBio milou = {
        "Milou", "MILOU", "",
        {
            "Fox terrier à poils durs, blanc, feu et noir.",
            "Quand quatre lignes partent, c'est des boules en hurlant de joie.",
            "",
            ""
        },
        2
    };
    static const BfCharBio owen = {
        "Owen Fugeur", "OWEN", "",
        {
            "Travailleur social, père d'Hugo Poudy, de Maxime et de Sam le Toucan Fugeur, alias Julien.",
            "Le nom a viré selon l'humeur du papier, mais les trois gars sont à moi.",
            "Je fais le suivi, je ferme les dossiers, pis je suis fier pareil.",
            "Quand le niveau monte, c'est moi qui passe. Beau travail, mes enfants."
        },
        4
    };
    static const BfCharBio helene = {
        "Hélène Latra", "Hélène Latra", "",
        {
            "Sous-ministre des affaires étrangères.",
            "Quand la pile déborde, j'arrive avec la tourtière, la soupe et les patates.",
            "Les amis de mes gars ont toujours une place à table, même après une défaite.",
            "Une défaite, ça se mange. On recommence après le dessert, mon grand."
        },
        4
    };
    switch (who) {
    case BF_CHAR_HUGO: return &hugo;
    case BF_CHAR_MAXIME: return &maxime;
    case BF_CHAR_SAM: return &sam;
    case BF_CHAR_FILOU: return &milou;
    case BF_CHAR_OWEN: return &owen;
    case BF_CHAR_HELENE: return &helene;
    default: return 0;
    }
}

static const char *hugo_intro[] = {
    "Moi c'est Hugo Poudy. Je vis à Vanier avec mon jumeau Sam le Toucan Fugeur, alias Julien.",
    "Je suis informaticien pour une grosse boîte d'avocats.",
    "Je veux Laurie dans le portrait, elle est hyper violente, la tarte part avant la phrase. Je lui jase à dix mètres avec un casque."
};
static const char *hugo_quip[] = {
    "Une ligne. Le dossier compile, mes poignets moins.",
    "Aïe! Laurie m'aurait déjà fessé pour moins que ça.",
    "Vanier, le jumeau, pis la boîte d'avocats.",
    "J'ai échappé la souris. Les jointures ont gagné.",
    "Vanier, le chantier, pis une ligne de plus dans le dossier.",
    "Si Laurie voit ce score, je mets le casque avant la phrase."
};
static const char *max_intro[] = {
    "Maxime Fugeur. Je vape, pis je pense à ma Honda Prelude noire sport.",
    "Elle gronde, elle a de l'allure, pis le nuage fait. C'est ça ma vie."
};
static const char *max_quip[] = {
    "Vapoteuse !", "Prelude !", "Hey, Owen.", "Hey Hélène, Hélène",
    "Badou, asti qu'un chicks, Badou, asti qu'un chicks"
};
static const char *sam_intro[] = {
    "Sam le Toucan Fugeur, alias Julien. Jumeau d'Hugo Poudy, on vit à Vanier.",
    "J'ai eu du gaz dans l'œil au poste. Depuis, un toucan me sort de la tête."
};
static const char *sam_quip[] = {
    "J'ai eu du gaz dans l'œil", "Asti que Charlotte est hot",
    "J'aime les chats, j'ai 18 chats maintenant", "Vanier c'est cool en esti",
    "Vanier c'est super cool", "Vive Vanier"
};
static const char *filou_intro[] = {
    "Lui, c'est Milou. Fox terrier à poils durs: blanc, feu et noir.",
    "Quand quatre lignes partent, c'est des boules en hurlant de joie."
};
static const char *filou_quip[] = {
    "Wouaf! Quatre lignes! Milou hurle de joie!",
    "Ouah ouah! Le poil dur se dresse, la queue part en hélice!",
    "Quatre d'un coup! Tout le voisinage entend Milou.",
    "Wouaf wouaf! Milou gratte le plancher de joie!",
    "Wouaf! Encore une ligne, le poil dur danse tout seul!",
    "Ouah! Le chantier tremble, Milou aussi, de joie!"
};
static const char *owen_intro[] = {
    "Owen Fugeur, travailleur social. Père d'Hugo Poudy, de Maxime et de Sam le Toucan Fugeur, alias Julien.",
    "Le nom a viré selon l'humeur du papier, mais les trois gars sont à moi. Je fais le suivi.",
    "Quand le palier monte, je ferme le dossier. Le père, lui, reste pour le prochain niveau."
};
static const char *owen_quip[] = {
    "Fin de palier. Owen Fugeur ferme le dossier: beau travail.",
    "Le gouvernement m'envoie, mais c'est le père qui est fier.",
    "Prochain niveau, mes enfants. Le suivi est à jour.",
    "Le chantier avance. Je note ça dans le dossier, pis je souris.",
    "Encore un palier. Les assurances paient pas, mais moi je suis fier.",
    "Suivi à jour, casque droit. On continue, la gang."
};
static const char *hel_intro[] = {
    "Hélène Latra, sous-ministre des affaires étrangères.",
    "Quand la pile déborde, j'apporte des petits plats aux amis de mes gars. Tourtière, soupe, patates.",
    "Diplomatie le jour, tourtière le soir. Une défaite a toujours droit au dessert."
};
static const char *hel_quip[] = {
    "Hélène, Hélène",
    "La pile a touché le plafond. Hélène arrive avec la tourtière.",
    "C'est correct, mon grand. Mange un peu, on recommence.",
    "Les petits plats sont chauds. Même une défaite a droit au dessert.",
    "Mange un peu, le chantier sera encore là après le dessert.",
    "La pile a gagné cette fois. La tourtière, elle, perd jamais.",
    "C'est correct. On ramasse les blocs, pis on remet ça."
};

int bf_win_qc_intro_lines(int who) {
    switch (who) {
    case BF_CHAR_HUGO: return 3;
    case BF_CHAR_MAXIME:
    case BF_CHAR_SAM:
    case BF_CHAR_FILOU: return 2;
    case BF_CHAR_OWEN:
    case BF_CHAR_HELENE: return 3;
    default: return 0;
    }
}

int bf_win_qc_quip_count(int who) {
    switch (who) {
    case BF_CHAR_HUGO: return 6;
    case BF_CHAR_MAXIME: return 5;
    case BF_CHAR_SAM: return 6;
    case BF_CHAR_FILOU: return 6;
    case BF_CHAR_OWEN: return 6;
    case BF_CHAR_HELENE: return 7;
    default: return 0;
    }
}

const char *bf_win_qc_speech(int who, int kind, int index) {
    const char **tab = 0;
    int n = 0;
    if (kind == BF_SPEECH_OVER)
        return (who == BF_CHAR_HELENE) ? "C'est correct, mon grand, mange un peu, on recommence." : "";
    if (kind == BF_SPEECH_INTRO) {
        n = bf_win_qc_intro_lines(who);
        switch (who) {
        case BF_CHAR_HUGO: tab = hugo_intro; break;
        case BF_CHAR_MAXIME: tab = max_intro; break;
        case BF_CHAR_SAM: tab = sam_intro; break;
        case BF_CHAR_FILOU: tab = filou_intro; break;
        case BF_CHAR_OWEN: tab = owen_intro; break;
        case BF_CHAR_HELENE: tab = hel_intro; break;
        default: return "";
        }
    } else if (kind == BF_SPEECH_QUIP) {
        n = bf_win_qc_quip_count(who);
        switch (who) {
        case BF_CHAR_HUGO: tab = hugo_quip; break;
        case BF_CHAR_MAXIME: tab = max_quip; break;
        case BF_CHAR_SAM: tab = sam_quip; break;
        case BF_CHAR_FILOU: tab = filou_quip; break;
        case BF_CHAR_OWEN: tab = owen_quip; break;
        case BF_CHAR_HELENE: tab = hel_quip; break;
        default: return "";
        }
    } else {
        return "";
    }
    if (!tab || index < 0 || index >= n) return "";
    return tab[index];
}

const char *bf_win_qc_speech_affiche(const BfView *v) {
    const char *qc;
    int who, kind, index;
    if (!v) return "";
    if (bf_win_speech_qc_texte()[0] && v->speech_who != 0)
        return bf_win_speech_qc_texte();
    who = v->speech_who;
    kind = v->speech_kind;
    index = v->speech_index;
    if (v->phase == BF_PHASE_INTRO) {
        who = v->intro_character ? v->intro_character : v->selected_character;
        kind = BF_SPEECH_INTRO;
        index = v->intro_line;
    }
    qc = bf_win_qc_speech(who, kind, index);
    if (qc && qc[0]) return qc;
    return v->speech_text ? v->speech_text : "";
}

int bf_win_qc_slogan_count(void) { return 6; }

const char *bf_win_qc_slogan(int index) {
    static const char *tab[] = {
        "Des blocs tombent, les assurances paient pas.",
        "Marcotte creuse, le chantier tient comme il peut.",
        "Bloc-Fugeur 3D: le puits, la gang, pis la tourtière.",
        "Vanier, le casque, pis des lignes à faire partir.",
        "Ici on empile pas pour le plaisir: on tient le fort.",
        "Owen fait le suivi. Hélène fait le manger. Toi, tu joues."
    };
    if (index < 0 || index >= 6) return "";
    return tab[index];
}

int bf_win_qc_ambiance_count(void) { return 6; }

const char *bf_win_qc_ambiance(int index) {
    static const char *tab[] = {
        "Le puits retient son souffle.",
        "Les blocs attendent leur tour, pas trop longtemps.",
        "Casque attaché, la gravité a pas d'ami.",
        "Une pièce à la fois, comme une journée de shop.",
        "Si ça monte trop, c'est Marcotte qui a creusé trop creux.",
        "Record ou pas, le chantier continue demain."
    };
    if (index < 0 || index >= 6) return "";
    return tab[index];
}

const char *bf_win_qc_over_titre(int score, int level, int lines, int best, int record_battu) {
    if (record_battu || (best > 0 && score > best))
        return "Record de la shop. Les assurances paient encore pas.";
    if (lines <= 0 && score < 40)
        return "Même pas une ligne. Marcotte a gagné cette ronde.";
    if (level >= 10 || score >= 8000)
        return "Chantier légendaire. Le puits a plié, pas toi tout de suite.";
    if (level >= 5 || score >= 2000)
        return "Belle run. La pile a fini par gagner, le moral reste.";
    if (lines >= 20)
        return "Pas mal de coffrage. On ramasse, on recommence.";
    return "Les blocs ont eu le dernier mot. Hélène sort la tourtière.";
}

const char *bf_win_qc_over_sous_titre(int score, int level, int lines, int record_battu) {
    (void)score;
    if (record_battu) return "Owen va le noter. Hélène sort quand même le dessert.";
    if (level >= 8) return "T'as tenu haut. Mange un peu, on reprend le chantier.";
    if (lines >= 40) return "Quarante lignes et plus. Le suivi est à jour.";
    return "C'est correct. Les p'tits plats sont chauds.";
}
