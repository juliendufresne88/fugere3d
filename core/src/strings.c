#include "blocfugeur.h"

const char *bf_ui(int id) {
    static const char *ui[BF_UI_COUNT] = {
        "Bloc-Fugeur 3D",
        "Des blocs tombent, les assurances paient pas. Marcotte Creuse...",
        "Entrée : les présentations",
        "Gauche et droite : niveau de départ",
        "Entrée ou Échap : sauter l'intro",
        "Pause. Les blocs retiennent leur souffle.",
        "P : continuer",
        "Q : retour au menu",
        "Partie terminée",
        "Pointage",
        "Record",
        "Niveau",
        "Lignes",
        "Prochaine",
        "Stats",
        "Gauche droite : bouger   Haut ou X : tourner   Z : l'autre sens",
        "Bas : descente lente   Espace : chute   P : pause",
        "Musique",
        "Voix"};
    if (id < 0 || id >= BF_UI_COUNT) return "";
    return ui[id];
}

const char *bf_mode_name(int mode) {
    switch (mode) {
    case BF_MODE_CLASSIQUE: return "Classique";
    case BF_MODE_MORPHOMANIE: return "Morphomanie";
    case BF_MODE_TEMPETE: return "Tempête des chaleurs";
    default: return "";
    }
}

const char *bf_mode_blurb(int mode) {
    switch (mode) {
    case BF_MODE_CLASSIQUE:
        return "La chute honnête. Un morph rare, un bonus de temps en temps.";
    case BF_MODE_MORPHOMANIE:
        return "Les pièces changent de forme en plein vol. Les chaînes s'emballent.";
    case BF_MODE_TEMPETE:
        return "Rythme serré, les couleurs tournent.";
    default:
        return "";
    }
}

const char *bf_piece_name(int piece) {
    switch (piece) {
    case BF_PIECE_BARRE: return "Barre";
    case BF_PIECE_CARRE: return "Carré";
    case BF_PIECE_TE: return "Té";
    case BF_PIECE_CROCHET_G: return "Crochet gauche";
    case BF_PIECE_CROCHET_D: return "Crochet droit";
    case BF_PIECE_ESSE: return "Esse";
    case BF_PIECE_ZEDE: return "Zède";
    default: return "";
    }
}

const char *bf_power_name(int power) {
    switch (power) {
    case BF_POWER_BOMBE: return "Bombe";
    case BF_POWER_ARC: return "Arc-en-ciel";
    case BF_POWER_PERCEUSE: return "Perceuse";
    case BF_POWER_SECOUSSE: return "Secousse";
    default: return "";
    }
}

const char *bf_character_name(int who) {
    switch (who) {
    case BF_CHAR_HUGO: return "Hugo Poudy";
    case BF_CHAR_MAXIME: return "Maxime Fugeur";
    case BF_CHAR_SAM: return "Sam le Toucan Fugeur, alias Julien";
    case BF_CHAR_FILOU: return "Milou";
    case BF_CHAR_OWEN: return "Owen Fugeur";
    case BF_CHAR_HELENE: return "Hélène Latra";
    default: return "";
    }
}

const char *bf_character_short_name(int who) {
    switch (who) {
    case BF_CHAR_HUGO: return "Hugo Poudy";
    case BF_CHAR_MAXIME: return "Maxime";
    case BF_CHAR_SAM: return "Sam";
    case BF_CHAR_FILOU: return "Milou";
    case BF_CHAR_OWEN: return "Owen";
    case BF_CHAR_HELENE: return "Hélène";
    default: return "";
    }
}

const char *bf_character_role(int who) {
    switch (who) {
    case BF_CHAR_HUGO: return "Informaticien, vit à Vanier";
    case BF_CHAR_MAXIME: return "Vapoteur, Prelude noire sport";
    case BF_CHAR_SAM: return "Jumeau d'Hugo Poudy, vit à Vanier";
    case BF_CHAR_FILOU: return "Fox terrier à poils durs";
    case BF_CHAR_OWEN: return "Travailleur social, père des trois";
    case BF_CHAR_HELENE: return "Sous-ministre des affaires étrangères";
    default: return "";
    }
}

const BfCharBio *bf_char_bio(int who) {
    static const BfCharBio hugo = {
        "Hugo Poudy",
        "POUDY",
        "",
        {
            "Je vis à Vanier avec mon jumeau Sam le Toucan Fugeur, alias Julien.",
            "Je suis informaticien pour une grosse boîte d'avocats.",
            "Je veux Laurie dans le portrait, elle est hyper violente, la tarte part avant la phrase.",
            "Je lui jase à dix mètres avec un casque."
        },
        4
    };
    static const BfCharBio maxime = {
        "Maxime Fugeur",
        "MAXIME",
        "",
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
        "Sam le Toucan Fugeur, alias Julien",
        "",
        {
            "Jumeau d'Hugo Poudy, on vit à Vanier.",
            "J'ai eu du gaz dans l'œil au poste.",
            "Depuis, un toucan me sort de la tête.",
            ""
        },
        3
    };
    static const BfCharBio milou = {
        "Milou",
        "MILOU",
        "",
        {
            "Fox terrier à poils durs, blanc, feu et noir.",
            "Quand quatre lignes partent, c'est des boules en hurlant de joie.",
            "",
            ""
        },
        2
    };
    static const BfCharBio owen = {
        "Owen Fugeur",
        "OWEN",
        "",
        {
            "Travailleur social, père d'Hugo Poudy, de Maxime et de Sam le Toucan Fugeur, alias Julien.",
            "",
            "",
            ""
        },
        1
    };
    static const BfCharBio helene = {
        "Hélène Latra",
        "Hélène Latra",
        "",
        {
            "Sous-ministre des affaires étrangères.",
            "",
            "",
            ""
        },
        1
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
    "Je veux Laurie dans le portrait, elle est hyper violente, la tarte part avant la phrase. Je lui jase à dix mètres avec un casque."};
static const char *hugo_quip[] = {
    "Une ligne. Le dossier compile, mes poignets moins.",
    "Aïe! Laurie m'aurait déjà fessé pour moins que ça.",
    "Vanier, le jumeau, pis la boîte d'avocats.",
    "J'ai échappé la souris. Les jointures ont gagné."};
static const char *max_intro[] = {
    "Maxime Fugeur. Je vape, pis je pense à ma Honda Prelude noire sport.",
    "Elle gronde, elle a de l'allure, pis le nuage fait. C'est ça ma vie."};
static const char *max_quip[] = {
    "Vapoteuse !",
    "Prelude !",
    "Hey, Owen.",
    "Hey Hélène, Hélène",
    "Badou, asti qu'un chicks, Badou, asti qu'un chicks"};
static const char *sam_intro[] = {
    "Sam le Toucan Fugeur, alias Julien. Jumeau d'Hugo Poudy, on vit à Vanier.",
    "J'ai eu du gaz dans l'œil au poste. Depuis, un toucan me sort de la tête."};
static const char *sam_quip[] = {
    "J'ai eu du gaz dans l'œil",
    "Asti que Charlotte est hot",
    "J'aime les chats, j'ai 18 chats maintenant",
    "Vanier c'est cool en esti",
    "Vanier c'est super cool",
    "Vive Vanier"};
static const char *filou_intro[] = {
    "Lui, c'est Milou. Fox terrier à poils durs: blanc, feu et noir.",
    "Quand quatre lignes partent, c'est des boules en hurlant de joie."};
static const char *filou_quip[] = {
    "Wouaf! Quatre lignes! Milou hurle de joie!",
    "Ouah ouah! Le poil dur se dresse, la queue part en hélice!",
    "Quatre d'un coup! Tout le voisinage entend Milou.",
    "Wouaf wouaf! Milou gratte le plancher de joie!"};
static const char *owen_intro[] = {
    "Owen Fugeur, travailleur social. Père d'Hugo Poudy, de Maxime et de Sam le Toucan Fugeur, alias Julien.",
    "Le nom a viré selon l'humeur du papier, mais les trois gars sont à moi. Je fais le suivi."};
static const char *owen_quip[] = {
    "Fin de palier. Owen Fugeur ferme le dossier: beau travail.",
    "Le gouvernement m'envoie, mais c'est le père qui est fier.",
    "Prochain niveau, mes enfants. Le suivi est à jour."};
static const char *hel_intro[] = {
    "Hélène Latra, sous-ministre des affaires étrangères.",
    "Quand la pile déborde, j'apporte des petits plats aux amis de mes gars. Tourtière, soupe, patates."};
static const char *hel_quip[] = {
    "Hélène, Hélène",
    "La pile a touché le plafond. Hélène arrive avec la tourtière.",
    "C'est correct, mon grand. Mange un peu, on recommence.",
    "Les petits plats sont chauds. Même une défaite a droit au dessert."};

const char *bf_over_narration(void) {
    return "Hélène arrive avec la fourchette. Les p'tits plats sont chauds.";
}

const char *bf_over_helene_line(void) {
    return "C'est correct, mon grand, mange un peu, on recommence.";
}

static int count_of(int who, int kind) {
    if (kind == BF_SPEECH_INTRO) {
        switch (who) {
        case BF_CHAR_HUGO: return 3;
        case BF_CHAR_MAXIME:
        case BF_CHAR_SAM:
        case BF_CHAR_FILOU:
        case BF_CHAR_OWEN:
        case BF_CHAR_HELENE: return 2;
        default: return 0;
        }
    }
    if (kind == BF_SPEECH_OVER) {
        return (who == BF_CHAR_HELENE) ? 1 : 0;
    }
    switch (who) {
    case BF_CHAR_HUGO: return 4;
    case BF_CHAR_MAXIME: return 5;
    case BF_CHAR_SAM: return 6;
    case BF_CHAR_FILOU: return 4;
    case BF_CHAR_OWEN: return 3;
    case BF_CHAR_HELENE: return 4;
    default: return 0;
    }
}

int bf_intro_lines(int who) { return count_of(who, BF_SPEECH_INTRO); }
int bf_quip_count(int who) { return count_of(who, BF_SPEECH_QUIP); }

const char *bf_speech_line(int who, int kind, int index) {
    const char **tab = 0;
    int n = count_of(who, kind);
    if (index < 0 || index >= n) return "";
    if (kind == BF_SPEECH_INTRO) {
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
        switch (who) {
        case BF_CHAR_HUGO: tab = hugo_quip; break;
        case BF_CHAR_MAXIME: tab = max_quip; break;
        case BF_CHAR_SAM: tab = sam_quip; break;
        case BF_CHAR_FILOU: tab = filou_quip; break;
        case BF_CHAR_OWEN: tab = owen_quip; break;
        case BF_CHAR_HELENE: tab = hel_quip; break;
        default: return "";
        }
    } else if (kind == BF_SPEECH_OVER) {
        return (who == BF_CHAR_HELENE) ? bf_over_helene_line() : "";
    } else {
        return "";
    }
    return tab[index];
}

int bf_script_count(void) {
    int n = BF_UI_COUNT;
    int who;
    for (who = BF_CHAR_HUGO; who <= BF_CHAR_HELENE; who++) {
        n += 2;
        n += bf_intro_lines(who);
        n += bf_quip_count(who);
    }
    n += BF_MODE_COUNT * 2;
    n += 7;
    n += 4;
    return n;
}

const char *bf_script_line(int index) {
    int who, i, cursor = 0;
    if (index < 0) return 0;
    if (index < BF_UI_COUNT) return bf_ui(index);
    cursor = BF_UI_COUNT;
    for (who = BF_CHAR_HUGO; who <= BF_CHAR_HELENE; who++) {
        if (index == cursor) return bf_character_name(who);
        cursor++;
        if (index == cursor) return bf_character_role(who);
        cursor++;
        for (i = 0; i < bf_intro_lines(who); i++) {
            if (index == cursor) return bf_speech_line(who, BF_SPEECH_INTRO, i);
            cursor++;
        }
        for (i = 0; i < bf_quip_count(who); i++) {
            if (index == cursor) return bf_speech_line(who, BF_SPEECH_QUIP, i);
            cursor++;
        }
    }
    for (i = 0; i < BF_MODE_COUNT; i++) {
        if (index == cursor) return bf_mode_name(i);
        cursor++;
        if (index == cursor) return bf_mode_blurb(i);
        cursor++;
    }
    for (i = 1; i <= 7; i++) {
        if (index == cursor) return bf_piece_name(i);
        cursor++;
    }
    for (i = 1; i <= 4; i++) {
        if (index == cursor) return bf_power_name(i);
        cursor++;
    }
    return 0;
}
