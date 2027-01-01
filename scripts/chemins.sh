# Résolution de chemins partagée par reembarquer-pong.sh et build-complet.sh.
# Chargé avec . depuis l'emplacement du script appelant.

normaliser_chemin() {
    local p="$1"
    local reste="$1"
    [ -n "$p" ] || { printf '\n'; return; }
    while [ "${reste#/}" != "$reste" ]; do
        reste="${reste#/}"
    done
    if [ -z "$reste" ]; then
        printf '/\n'
        return
    fi
    while [ "$p" != "/" ] && [ "${p%/}" != "$p" ]; do
        p="${p%/}"
    done
    case "$p" in
        //*)
            while [ "${p#//}" != "$p" ]; do
                p="/${p#//}"
            done
            ;;
    esac
    printf '%s\n' "$p"
}

joindre_chemin() {
    local base="$1"
    local nom="$2"
    if [ "$base" = "/" ]; then
        printf '/%s\n' "$nom"
    else
        printf '%s/%s\n' "$base" "$nom"
    fi
}

parent_chemin() {
    local p="$1"
    p=$(normaliser_chemin "$p")
    if [ "$p" = "/" ]; then
        printf '/\n'
        return
    fi
    p="${p%/*}"
    [ -n "$p" ] || p="/"
    normaliser_chemin "$p"
}

chemin_est_sous() {
    local enfant="$1"
    local parent="$2"
    [ "$enfant" = "$parent" ] && return 1
    if [ "$parent" = "/" ]; then
        case "$enfant" in
            /*) return 0 ;;
        esac
        return 1
    fi
    case "$enfant" in
        "$parent"/*) return 0 ;;
    esac
    return 1
}

noter_echec_chemin() {
    CHEMIN_CAUSE="$1"
    CHEMIN_FAUTIF="$2"
    printf 'CHEMIN_CAUSE=%s\n' "$CHEMIN_CAUSE" >&2
    printf 'CHEMIN_FAUTIF=%s\n' "$CHEMIN_FAUTIF" >&2
}

# Résout sans python3 ni realpath. Chaque lien est suivi avant d'appliquer ...
# Seul le chemin demandé est parcouru : une boucle ailleurs dans l'arbre ne compte pas.
# LIENS_SUIVIS est global pour cette résolution.
resoudre_sans_outil() {
    local cible="$1"
    local abs reste comp candidat lien resolu err
    case "$cible" in
        /*) abs=$(normaliser_chemin "$cible") ;;
        *) abs=$(normaliser_chemin "$(pwd -P)/$cible") ;;
    esac
    resolu="/"
    reste="${abs#/}"
    while [ -n "$reste" ]; do
        comp="${reste%%/*}"
        if [ "$reste" = "$comp" ]; then
            reste=""
        else
            reste="${reste#*/}"
        fi
        [ -n "$comp" ] || continue
        [ "$comp" = "." ] && continue
        if [ "$comp" = ".." ]; then
            resolu=$(parent_chemin "$resolu")
            continue
        fi
        candidat=$(joindre_chemin "$resolu" "$comp")
        if [ -L "$candidat" ]; then
            LIENS_SUIVIS=$((LIENS_SUIVIS + 1))
            if [ "$LIENS_SUIVIS" -gt 40 ]; then
                noter_echec_chemin boucle "$candidat"
                return 1
            fi
            if ! lien=$(readlink "$candidat" 2>/dev/null); then
                if [ ! -r "$candidat" ]; then
                    noter_echec_chemin permission "$candidat"
                else
                    noter_echec_chemin absent "$candidat"
                fi
                return 1
            fi
            case "$lien" in
                /*) resolu=$(resoudre_sans_outil "$lien") || return 1 ;;
                *) resolu=$(resoudre_sans_outil "$(joindre_chemin "$(parent_chemin "$candidat")" "$lien")") || return 1 ;;
            esac
            continue
        fi
        if [ -d "$candidat" ]; then
            if ! resolu=$(cd -P -- "$candidat" && pwd -P); then
                noter_echec_chemin permission "$candidat"
                return 1
            fi
            resolu=$(normaliser_chemin "$resolu")
            continue
        fi
        if [ -e "$candidat" ] && [ ! -r "$candidat" ]; then
            noter_echec_chemin permission "$candidat"
            return 1
        fi
        resolu="$candidat"
    done
    normaliser_chemin "$resolu"
}

chemin_reel() {
    local cible="$1"
    local resolu="" py=""
    CHEMIN_CAUSE=""
    CHEMIN_FAUTIF="$cible"
    if command -v python3 >/dev/null 2>&1; then
        PYERR=$(mktemp) || {
            noter_echec_chemin absent "$cible"
            return 1
        }
        trap 'rm -f "$PYERR"; trap - RETURN' RETURN
        py=$(python3 -c '
import errno, os, sys
p = sys.argv[1]

def signaler(exc):
    if getattr(exc, "errno", None) == errno.ELOOP:
        sys.stderr.write("BOUCLE\n")
        sys.exit(40)
    if getattr(exc, "errno", None) in (errno.EACCES, errno.EPERM):
        sys.stderr.write("PERMISSION\n")
        sys.exit(13)
    sys.exit(1)

def detecter_boucle(chemin):
    compteur = [0]
    def marcher(cible):
        if not os.path.isabs(cible):
            cible = os.getcwd() + "/" + cible
        resolu = "/"
        reste = cible
        while reste.startswith("/"):
            reste = reste[1:]
        while reste:
            if "/" in reste:
                comp, reste = reste.split("/", 1)
            else:
                comp, reste = reste, ""
            if not comp or comp == ".":
                continue
            if comp == "..":
                if resolu != "/":
                    resolu = resolu.rsplit("/", 1)[0] or "/"
                continue
            candidat = "/" + comp if resolu == "/" else resolu + "/" + comp
            try:
                os.lstat(candidat)
            except FileNotFoundError:
                return candidat if not reste else candidat + "/" + reste
            except OSError as exc:
                signaler(exc)
            if os.path.islink(candidat):
                compteur[0] += 1
                if compteur[0] > 40:
                    sys.stderr.write("BOUCLE\n")
                    sys.exit(40)
                try:
                    lien = os.readlink(candidat)
                except OSError as exc:
                    signaler(exc)
                if os.path.isabs(lien):
                    resolu = marcher(lien)
                else:
                    parent = candidat.rsplit("/", 1)[0] or "/"
                    resolu = marcher(parent + "/" + lien)
                continue
            resolu = candidat
        return resolu
    marcher(chemin)

def resoudre_sans_strict(chemin):
    detecter_boucle(chemin)
    print(os.path.realpath(chemin))

try:
    print(os.path.realpath(p, strict=True))
except TypeError:
    try:
        resoudre_sans_strict(p)
    except OSError as exc:
        signaler(exc)
except FileNotFoundError:
    try:
        print(os.path.realpath(p, strict=False))
    except TypeError:
        try:
            resoudre_sans_strict(p)
        except OSError as exc:
            signaler(exc)
except OSError as exc:
    signaler(exc)
' "$cible" 2>"$PYERR") || py=""
        if [ -n "$py" ]; then
            resolu="$py"
        elif grep -q BOUCLE "$PYERR" 2>/dev/null; then
            noter_echec_chemin boucle "$cible"
            return 1
        elif grep -q PERMISSION "$PYERR" 2>/dev/null; then
            noter_echec_chemin permission "$cible"
            return 1
        fi
    fi
    if [ -z "$resolu" ] && command -v realpath >/dev/null 2>&1; then
        if resolu=$(realpath -- "$cible" 2>/dev/null); then
            :
        else
            resolu=""
            if realpath -- "$cible" 2>&1 | grep -qi 'Too many levels\|symbolic'; then
                noter_echec_chemin boucle "$cible"
                return 1
            fi
        fi
    fi
    if [ -z "$resolu" ]; then
        if ! command -v readlink >/dev/null 2>&1; then
            noter_echec_chemin aucun_outil "$cible"
            return 1
        fi
        LIENS_SUIVIS=0
        ERR_RESOLVE=$(mktemp)
        resolu=$(resoudre_sans_outil "$cible" 2>"$ERR_RESOLVE") || resolu=""
        if [ -z "$resolu" ]; then
            lire_echec_chemin "$ERR_RESOLVE"
        fi
        rm -f "$ERR_RESOLVE"
    fi
    if [ -z "$resolu" ]; then
        [ -n "${CHEMIN_CAUSE:-}" ] || noter_echec_chemin absent "$cible"
        printf 'CHEMIN_CAUSE=%s\n' "$CHEMIN_CAUSE" >&2
        printf 'CHEMIN_FAUTIF=%s\n' "$CHEMIN_FAUTIF" >&2
        return 1
    fi
    normaliser_chemin "$resolu"
}

lire_echec_chemin() {
    local fichier="$1"
    CHEMIN_CAUSE=$(sed -n 's/^CHEMIN_CAUSE=//p' "$fichier" | tail -n 1)
    CHEMIN_FAUTIF=$(sed -n 's/^CHEMIN_FAUTIF=//p' "$fichier" | tail -n 1)
}

# lire_echec_chemin est défini plus bas ; resoudre l'utilise seulement via chemin_reel.

expliquer_echec_chemin() {
    local role="$1"
    local chemin="$2"
    case "${CHEMIN_CAUSE:-}" in
        boucle)
            echo "$role refuse : boucle de liens détectée après 40 liens ($CHEMIN_FAUTIF)."
            echo "Retirer ou corriger le lien fautif, puis relancer."
            ;;
        absent)
            echo "$role refuse : composante absente ($CHEMIN_FAUTIF)."
            echo "Vérifier que le chemin existe, puis relancer."
            ;;
        permission)
            echo "$role refuse : permission refusée ($CHEMIN_FAUTIF)."
            echo "Corriger les droits d'accès, puis relancer."
            ;;
        aucun_outil)
            echo "$role refuse : aucun outil de résolution (python3, realpath ou cd -P)."
            echo "Installer python3 ou realpath, puis relancer."
            ;;
        *)
            echo "$role refuse : impossible de résoudre le chemin ($chemin)."
            echo "Vérifier le chemin, puis relancer."
            ;;
    esac
}
