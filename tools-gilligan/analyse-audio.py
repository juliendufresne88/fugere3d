#!/usr/bin/env python3
"""Contrôle audio par mesure des 120 MP3 de la revue ElevenLabs (aucune écoute à l'oreille possible).
Mesures : LUFS intégré / LRA / true peak (ffmpeg ebur128, suréchantillonnage ×4), écrêtage, silences de tête et de
queue, fin coupée, clics internes, raccord de boucle, spectre (bandes, centroïde, rolloff, coupure HF), stéréo
(corrélation L/R, rapport side/mid), offset DC. Écrit analyse-audio.json + analyse-audio.md (+ proposition
d'égalisation de loudness, NON appliquée)."""
import json, os, re, subprocess, sys, statistics as st
import numpy as np
ROOT = sys.argv[1] if len(sys.argv) > 1 else "/workspace/tetris-gilligan/audio-review"
SR = 44100
rev = json.load(open(os.path.join(ROOT, "review.json")))

def decode(path):
    raw = subprocess.run(["ffmpeg", "-v", "error", "-i", path, "-f", "f32le", "-ac", "2", "-ar", str(SR), "-"],
                         capture_output=True, check=True).stdout
    return np.frombuffer(raw, np.float32).reshape(-1, 2).astype(np.float64)

def ebur(path):
    r = subprocess.run(["ffmpeg", "-hide_banner", "-nostats", "-i", path, "-filter_complex", "ebur128=peak=true", "-f", "null", "-"],
                       capture_output=True, text=True).stderr
    summ = r[r.rfind("Summary:"):]
    g = lambda k: float(re.search(k + r":\s+(-?[\d.]+|-inf)", summ).group(1).replace("-inf", "-120"))
    return g("I"), g("LRA"), g("Peak")

def db(x): return 20 * np.log10(max(x, 1e-12))

def analyse(path, loop, kind):
    x = decode(path); n = len(x); m = x.mean(1)
    I, LRA, TP = ebur(path)
    out = {"dur": n / SR, "lufs": I, "lra": LRA, "tp": TP}
    a = np.abs(x)
    out["peak_sample_db"] = db(a.max())
    # écrêtage : plages d'au moins 3 échantillons consécutifs ≥ 0,999 (ou plateau exact au maximum)
    clip = 0
    for c in range(2):
        hot = a[:, c] >= 0.999
        runs = np.diff(np.flatnonzero(np.diff(np.r_[0, hot.astype(np.int8), 0]))) if hot.any() else []
        clip += int(sum(1 for r in runs[::2] if r >= 3)) if len(runs) else 0
    out["clip_runs"] = clip
    # silences (seuil −60 dBFS sur fenêtres de 5 ms)
    w = int(SR * 0.005); nb = n // w
    env = np.sqrt((m[: nb * w].reshape(nb, w) ** 2).mean(1)) + 1e-12
    envdb = 20 * np.log10(env)
    loud = np.flatnonzero(envdb > -60)
    out["lead_sil"] = (loud[0] * w / SR) if len(loud) else out["dur"]
    out["tail_sil"] = ((nb - 1 - loud[-1]) * w / SR) if len(loud) else out["dur"]
    # fin coupée : dernières 10 ms encore fortes (> −30 dBFS RMS) sur un son non bouclé
    last = m[-int(SR * 0.01):]
    out["end_rms_db"] = db(np.sqrt((last ** 2).mean()))
    first = m[: int(SR * 0.01)]
    out["start_rms_db"] = db(np.sqrt((first ** 2).mean()))
    # clics internes : saut d'échantillon > 12 × p99,9 des sauts et > 0,25 en absolu
    d = np.abs(np.diff(x, axis=0)).max(1)
    thr = max(np.percentile(d, 99.9) * 12, 0.25)
    out["clicks"] = int((d > thr).sum())
    # raccord de boucle : saut fin→début comparé aux sauts ordinaires ; continuité d'énergie (50 ms)
    if loop:
        seam = float(np.abs(x[0] - x[-1]).max())
        typical = float(np.percentile(d, 99))
        e_end = np.sqrt((m[-int(SR * 0.05):] ** 2).mean()); e_beg = np.sqrt((m[: int(SR * 0.05)] ** 2).mean())
        out["seam_jump"] = seam; out["seam_ratio"] = seam / max(typical, 1e-9)
        out["seam_energy_db"] = abs(db(e_end) - db(e_beg))
    # spectre (moyenne de Welch, fenêtres 4096)
    seg = 4096
    if n >= seg:
        k = (n - seg) // (seg // 2) + 1
        win = np.hanning(seg); P = np.zeros(seg // 2 + 1)
        for i in range(min(k, 400)):
            s = m[i * (seg // 2): i * (seg // 2) + seg] * win; P += np.abs(np.fft.rfft(s)) ** 2
        f = np.fft.rfftfreq(seg, 1 / SR); tot = P.sum() + 1e-20
        bands = {"sub<60": (0, 60), "basses 60-250": (60, 250), "médiums 250-2k": (250, 2000), "présence 2-6k": (2000, 6000), "aigus>6k": (6000, 22050)}
        out["bands"] = {b: round(100 * P[(f >= lo) & (f < hi)].sum() / tot, 1) for b, (lo, hi) in bands.items()}
        out["centroid"] = float((f * P).sum() / tot)
        c = np.cumsum(P) / tot
        out["rolloff95"] = float(f[np.searchsorted(c, 0.95)])
        # coupure HF : plus haute fréquence dont le niveau dépasse (max − 70 dB)
        Pd = 10 * np.log10(P + 1e-20); ok = np.flatnonzero(Pd > Pd.max() - 70)
        out["hf_cut"] = float(f[ok[-1]]) if len(ok) else 0.0
    # stéréo
    L, R = x[:, 0], x[:, 1]
    corr = float(np.corrcoef(L, R)[0, 1]) if L.std() > 1e-9 and R.std() > 1e-9 else 1.0
    mid = (L + R) / 2; side = (L - R) / 2
    out["corr"] = corr
    out["side_mid_db"] = db(np.sqrt((side ** 2).mean())) - db(np.sqrt((mid ** 2).mean()))
    out["stereo"] = "mono (canaux identiques)" if out["side_mid_db"] < -40 else ("quasi mono" if out["side_mid_db"] < -20 else "stéréo")
    out["dc"] = float(np.abs(x.mean(0)).max())
    return out

TARGET = {"musique": -16.0, "boucle": -22.0, "son": -18.0}
def cat(row): return "musique" if row["type"] == "musique" else ("boucle" if row["loop"] else "son")

res = []
for row in rev["rows"]:
    for k, v in enumerate(row["v"]):
        p = os.path.join(ROOT, v["file"])
        a = analyse(p, row["loop"], row["type"])
        a.update({"scene": row["scene"], "item": row["item"], "type": row["type"], "loop": row["loop"], "version": "v%d" % (k + 1),
                  "file": v["file"], "cat": cat(row)})
        res.append(a)
        print("%-28s %s %6.1f LUFS tp %5.1f" % (row["item"], a["version"], a["lufs"], a["tp"]), flush=True)

# drapeaux
for a in res:
    fl = []; nt = []
    t = TARGET[a["cat"]]
    if a["tp"] > -1.0: fl.append("true peak %.1f dBTP > −1" % a["tp"])
    if a["clip_runs"]: fl.append("écrêtage (%d plages)" % a["clip_runs"])
    if a["lufs"] < t - 4: fl.append("trop faible : %.1f LUFS (cible %.0f)" % (a["lufs"], t))
    if a["lufs"] > t + 3: fl.append("trop fort : %.1f LUFS (cible %.0f)" % (a["lufs"], t))
    if not a["loop"]:
        if a["lead_sil"] > 0.12 and a["cat"] == "son": fl.append("silence de tête %.2f s (retard au déclenchement)" % a["lead_sil"])
        if a["tail_sil"] > 0.6: nt.append("silence de queue %.2f s" % a["tail_sil"])
        if a["end_rms_db"] > -30 and a["type"] == "son": fl.append("fin abrupte (%.0f dBFS dans les 10 dernières ms)" % a["end_rms_db"])
        if a["type"] == "musique" and a["end_rms_db"] > -24: fl.append("musique coupée net à la fin (%.0f dBFS)" % a["end_rms_db"])
    else:
        if a.get("seam_ratio", 0) > 4: fl.append("raccord de boucle : saut %.3f (×%.1f le saut normal)" % (a["seam_jump"], a["seam_ratio"]))
        if a.get("seam_energy_db", 0) > 3: fl.append("raccord de boucle : écart d'énergie %.1f dB" % a["seam_energy_db"])
    if a["clicks"]: fl.append("%d clic(s) interne(s) probable(s)" % a["clicks"])
    if a["stereo"] != "stéréo":
        (fl if a["cat"] in ("musique", "boucle") else nt).append(a["stereo"] + " (side/mid %.0f dB)" % a["side_mid_db"])
    if a["corr"] < -0.2: fl.append("corrélation L/R négative %.2f (risque d'annulation en mono)" % a["corr"])
    BRIGHT = ("glass", "sparkle", "squeegee", "Tweet", "whoosh", "drum", "percussion", "bonk", "Grab", "feather", "Flap", "lens", "wand", "punk", "Slide", "Fall")
    if a["type"] == "musique" and a.get("hf_cut", 22050) < 15000:
        fl.append("musique terne : presque rien au-dessus de %.1f kHz" % (a["hf_cut"] / 1000))
    elif any(b in a["item"] for b in BRIGHT) and a.get("hf_cut", 22050) < 10000:
        fl.append("son sourd pour sa catégorie : coupure ≈ %.1f kHz, centroïde %.0f Hz" % (a["hf_cut"] / 1000, a.get("centroid", 0)))
    if a["dc"] > 0.01: fl.append("offset DC %.3f" % a["dc"])
    if a["lra"] > 15 and a["cat"] != "musique": nt.append("dynamique très large (LRA %.0f LU)" % a["lra"])
    a["flags"] = fl; a["notes"] = nt
# écart v1/v2
by = {}
for a in res: by.setdefault(a["item"], []).append(a)
for it, vs in by.items():
    if len(vs) == 2 and abs(vs[0]["lufs"] - vs[1]["lufs"]) > 3:
        for a in vs: a["flags"].append("v1/v2 écart de loudness %.1f LU" % abs(vs[0]["lufs"] - vs[1]["lufs"]))

# proposition d'égalisation (non appliquée) : gain vers la cible, plafonné par le true peak (−1 dBTP)
for a in res:
    t = TARGET[a["cat"]]
    want = t - a["lufs"]; room = -1.0 - a["tp"]
    a["gain_propose"] = round(want, 1)
    a["gain_possible_sans_limiteur"] = round(min(want, room), 1)
    a["limiteur_requis_db"] = round(max(0.0, want - room), 1)

json.dump(res, open(os.path.join(ROOT, "analyse-audio.json"), "w"), ensure_ascii=False, indent=1)

# rapport
L = []
L.append("# Contrôle audio par mesure — revue ElevenLabs (120 MP3)\n")
L.append("Mesuré le 26 nov. 2026 sur le box (ffmpeg ebur128 + numpy). **Rien n'a été écouté à l'oreille** : ces mesures repèrent des défauts techniques, pas la qualité artistique ni la pertinence du son.\n")
L.append("Cibles utilisées : musiques −16 LUFS, ambiances en boucle −22 LUFS, sons ponctuels −18 LUFS, true peak ≤ −1 dBTP.\n")
nfl = sum(1 for a in res if a["flags"])
L.append("## Résumé\n")
L.append("- Fichiers : %d (60 éléments × v1/v2) ; tous décodés à 44,1 kHz." % len(res))
L.append("- Stéréo : %d stéréo, %d quasi mono, %d mono." % tuple(sum(1 for a in res if a["stereo"] == s) for s in ["stéréo", "quasi mono", "mono (canaux identiques)"]))
L.append("- Écrêtage : %d fichier(s) ; true peak > −1 dBTP : %d." % (sum(1 for a in res if a["clip_runs"]), sum(1 for a in res if a["tp"] > -1)))
L.append("- Fichiers signalés (problèmes) : %d sur %d ; éléments dont les DEUX versions sont signalées : %s.\n" % (nfl, len(res), ", ".join(sorted({a["item"] for a in res if a["flags"] and all(b["flags"] for b in res if b["item"] == a["item"])})) or "aucun"))
L.append("## Fichiers suspects (problèmes mesurés)\n")
L.append("| Scène | Élément | Version | LUFS | dBTP | Problèmes |")
L.append("|---|---|---|---|---|---|")
for a in res:
    if a["flags"]:
        L.append("| %s | %s | %s | %.1f | %.1f | %s |" % (a["scene"], a["item"], a["version"], a["lufs"], a["tp"], " ; ".join(a["flags"])))
L.append("\n## Remarques (sans gravité)\n")
L.append("Sons ponctuels quasi mono (normal pour un impact), silences de fin (le son s'arrête avant la fin du fichier), dynamique large.\n")
L.append("| Élément | Version | Remarques |")
L.append("|---|---|---|")
for a in res:
    if a["notes"]:
        L.append("| %s | %s | %s |" % (a["item"], a["version"], " ; ".join(a["notes"])))
L.append("\n## Toutes les mesures\n")
L.append("| Scène | Élément | V | Durée s | LUFS | LRA | dBTP | Tête s | Queue s | Stéréo (side/mid dB, corr) | Centroïde Hz | Coupure kHz | Graves/Méd/Aigus % | Boucle (saut ×, ΔdB) |")
L.append("|---|---|---|---|---|---|---|---|---|---|---|---|---|---|")
for a in res:
    b = a.get("bands", {})
    lo = b.get("sub<60", 0) + b.get("basses 60-250", 0); mi = b.get("médiums 250-2k", 0); hi = b.get("présence 2-6k", 0) + b.get("aigus>6k", 0)
    loop = ("×%.1f, %.1f" % (a["seam_ratio"], a["seam_energy_db"])) if a["loop"] else "—"
    L.append("| %s | %s | %s | %.2f | %.1f | %.1f | %.1f | %.2f | %.2f | %s (%.0f, %.2f) | %.0f | %.1f | %.0f/%.0f/%.0f | %s |" % (
        a["scene"], a["item"], a["version"], a["dur"], a["lufs"], a["lra"], a["tp"], a["lead_sil"], a["tail_sil"], a["stereo"],
        a["side_mid_db"], a["corr"], a.get("centroid", 0), a.get("hf_cut", 0) / 1000, lo, mi, hi, loop))
L.append("\n## Proposition d'égalisation de loudness (NON appliquée)\n")
L.append("Gain vers la cible de la catégorie ; quand le true peak empêche d'y arriver, la colonne « limiteur » indique de combien de dB il faudrait limiter (limiteur true peak −1 dBTP, attaque courte) pour atteindre la cible. Alternative sans limiteur : appliquer seulement le « gain possible ».\n")
L.append("| Élément | V | Catégorie | LUFS | Cible | Gain voulu dB | Gain possible sans limiteur | Limiteur dB |")
L.append("|---|---|---|---|---|---|---|---|")
for a in res:
    if abs(a["gain_propose"]) >= 1.0:
        L.append("| %s | %s | %s | %.1f | %.0f | %+.1f | %+.1f | %.1f |" % (a["item"], a["version"], a["cat"], a["lufs"], TARGET[a["cat"]], a["gain_propose"], a["gain_possible_sans_limiteur"], a["limiteur_requis_db"]))
L.append("\nCommande type (exemple, non exécutée) : `ffmpeg -i in.mp3 -af \"volume=+XdB,alimiter=limit=0.89:attack=1:release=50\" -c:a libmp3lame -b:a 192k out.mp3`.\n")
open(os.path.join(ROOT, "analyse-audio.md"), "w").write("\n".join(L) + "\n")
print("ANALYSE_TERMINEE", nfl, "fichiers signalés")
