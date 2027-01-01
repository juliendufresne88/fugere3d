#!/usr/bin/env python3
"""Vérifie le paquet Windows : musique fichier, mode strict et développement.

Le client Windows (music_file_win.c) cherche, à côté de BlocFugeur3D.exe :
  music/<tune>/NN-style-vN.flac     96 boucles v3
  music-v4/<tune>/NN-style-vN.flac  96 boucles v4
  music/NN-*.flac                   13 boucles plates héritées

Le paquet est strict par défaut. --allow-missing-music est réservé au
développement. Ce test contrôle aussi que l'installateur Inno Setup liste
les sous-dossiers dans [Files].
"""
from __future__ import annotations

import os
import shutil
import subprocess
import sys
import zipfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
PACK = ROOT / "windows" / "pack-windows.sh"
ISS = ROOT / "windows" / "installer" / "BlocFugeur3D.iss"
CHECK = ROOT / "windows" / "check_music_win.py"
ZIP = ROOT / "dist" / "Bloc-Fugere-3D-win64.zip"
STAGE_PREFIX = "Bloc-Fugere-3D-win64/"

sys.path.insert(0, str(ROOT / "windows"))
from check_music_win import expected_flac_relpaths  # noqa: E402

ISS_MARKERS = [
    r"music\korobeiniki\*",
    r"music\fee-dragee\*",
    r"music-v4\korobeiniki\*",
    r"music-v4\fee-dragee\*",
    r"{app}\music\korobeiniki",
    r"{app}\music\fee-dragee",
    r"{app}\music-v4\korobeiniki",
    r"{app}\music-v4\fee-dragee",
    r"{app}\music",
    r"{app}\music-v4",
]

ok = 0
fail = 0


def check(cond: bool, msg: str) -> None:
    global ok, fail
    print(("  OK     " if cond else "  ÉCHEC  ") + msg)
    ok += int(cond)
    fail += int(not cond)


def backup_dir(path: Path) -> Path | None:
    if not path.exists():
        return None
    bak = path.with_name(path.name + ".bak-test-musique")
    if bak.exists():
        shutil.rmtree(bak)
    path.rename(bak)
    return bak


def restore_dir(path: Path, bak: Path | None) -> None:
    if path.exists():
        shutil.rmtree(path)
    if bak is not None and bak.exists():
        bak.rename(path)


def write_bytes(rel: str, payload: bytes) -> None:
    dest = ROOT / rel
    dest.parent.mkdir(parents=True, exist_ok=True)
    dest.write_bytes(payload)


def write_incomplete_fixtures() -> None:
    write_bytes("macos/music/korobeiniki/01-puce-v1.flac", b"BF-MUS-V3-KORO-FLAC")
    write_bytes("macos/music-v4/fee-dragee/24-trip-hop-v2.flac", b"BF-MUS-V4-FEE-FLAC")
    write_bytes("macos/music/01-guitare-electrique.flac", b"BF-MUS-LEGACY-FLAC")


def write_complete_fixtures() -> dict[str, bytes]:
    payloads: dict[str, bytes] = {}
    for rel in expected_flac_relpaths():
        payload = f"BF-FLAC:{rel}".encode("ascii")
        payloads[rel] = payload
        if rel.startswith("music-v4/"):
            write_bytes("macos/" + rel, payload)
        else:
            write_bytes("macos/" + rel, payload)
    return payloads


def check_iss() -> None:
    print("=== installateur Inno Setup ===")
    check(ISS.is_file(), "windows/installer/BlocFugeur3D.iss présent")
    text = ISS.read_text(encoding="utf-8", errors="replace") if ISS.is_file() else ""
    files_section = ""
    in_files = False
    for line in text.splitlines():
        stripped = line.strip()
        if stripped.lower() == "[files]":
            in_files = True
            continue
        if in_files and stripped.startswith("[") and stripped.endswith("]"):
            break
        if in_files:
            files_section += line + "\n"
    check("[Files]" in text, "section [Files] présente")
    for marker in ISS_MARKERS:
        check(marker in files_section, f".iss [Files] liste {marker}")
    check("recursesubdirs" in files_section, ".iss conserve les sous-dossiers (recursesubdirs)")
    pack_text = PACK.read_text(encoding="utf-8", errors="replace") if PACK.is_file() else ""
    check("windows/music-v4" in pack_text, "pack-windows.sh copie windows/music-v4")
    check("macos/music-v4" in pack_text, "pack-windows.sh copie macos/music-v4")
    check("macos/music" in pack_text, "pack-windows.sh copie macos/music")
    check("--allow-missing-music" in pack_text, "pack-windows.sh documente --allow-missing-music")
    check(CHECK.is_file(), "windows/check_music_win.py présent")
    expected = expected_flac_relpaths()
    check(len(expected) == 96 + 96 + 13, f"catalogue attendu : {len(expected)} FLAC")
    ci = (ROOT / ".github" / "workflows" / "ci.yml").read_text(encoding="utf-8")
    win = (ROOT / ".github" / "workflows" / "windows.yml").read_text(encoding="utf-8")
    check("--allow-missing-music" in ci, "CI développement utilise --allow-missing-music")
    check("Release Windows" in ci and "pack-windows.sh" in ci, "CI release Windows stricte")
    check("BF_ALLOW_MISSING_MUSIC=ON" in win, "job Windows développement autorise la musique manquante")
    check("Release Windows (musique stricte)" in win, "job Windows release strict")


def run_pack(extra: list[str] | None = None, env: dict[str, str] | None = None) -> subprocess.CompletedProcess[str]:
    if ZIP.exists():
        ZIP.unlink()
    cmd = ["bash", str(PACK)]
    if extra:
        cmd.extend(extra)
    run_env = os.environ.copy()
    run_env.pop("BF_ALLOW_MISSING_MUSIC", None)
    if env:
        run_env.update(env)
    return subprocess.run(cmd, cwd=ROOT, capture_output=True, text=True, env=run_env)


def check_zip(payloads: dict[str, bytes]) -> None:
    print("=== zip pack-windows.sh ===")
    check(ZIP.is_file(), f"archive {ZIP.relative_to(ROOT)} produite")
    if not ZIP.is_file():
        return
    with zipfile.ZipFile(ZIP) as zf:
        names = set(zf.namelist())
        missing = 0
        empty = 0
        intact = 0
        for rel, payload in payloads.items():
            member = STAGE_PREFIX + rel
            if member not in names:
                missing += 1
                continue
            data = zf.read(member)
            if len(data) <= 0:
                empty += 1
            elif data == payload:
                intact += 1
        check(missing == 0, f"zip contient les {len(payloads)} FLAC attendus")
        check(empty == 0, "aucun FLAC du zip n'est vide")
        check(intact == len(payloads), "contenu des FLAC du zip intact")
        sample = "music/korobeiniki/01-puce-v1.flac"
        check(STAGE_PREFIX + sample in names, f"zip contient {sample} à côté de l'exe")
        check(STAGE_PREFIX + "music-v4/fee-dragee/24-trip-hop-v2.flac" in names,
              "zip contient music-v4/fee-dragee/24-trip-hop-v2.flac")
        check(STAGE_PREFIX + "music/13-folklore.flac" in names, "zip contient le FLAC hérité music/13-folklore.flac")


def main() -> int:
    print("=== catalogue musique Windows ===")
    check(PACK.is_file(), "windows/pack-windows.sh présent")
    check_iss()

    mingw = os.environ.get("MINGW_CC", "x86_64-w64-mingw32-gcc")
    if shutil.which(mingw) is None:
        print(f"compilateur MinGW introuvable ({mingw}) : paquet non reconstruit")
        print(f"RÉSULTAT test_pack_windows_music : {ok} OK, {fail} ÉCHEC")
        return 1 if fail else 0

    watched = [
        ROOT / "macos" / "music",
        ROOT / "macos" / "music-v4",
        ROOT / "windows" / "music",
        ROOT / "windows" / "music-v4",
    ]
    backups = {p: backup_dir(p) for p in watched}
    try:
        print("=== mode strict : FLAC manquants ===")
        write_incomplete_fixtures()
        strict = run_pack()
        combined = (strict.stdout or "") + (strict.stderr or "")
        check(strict.returncode != 0, f"strict échoue si un FLAC manque (code {strict.returncode})")
        check("FLAC manquant" in combined, "strict liste les FLAC manquants")
        check("music/korobeiniki/01-puce-v2.flac" in combined, "strict nomme un FLAC v3 absent")
        check("music-v4/korobeiniki/01-puce-v1.flac" in combined, "strict nomme un FLAC v4 absent")
        check("music/13-folklore.flac" in combined, "strict nomme un FLAC hérité absent")

        print("=== développement : --allow-missing-music ===")
        allowed = run_pack(["--allow-missing-music"])
        allow_err = allowed.stderr or ""
        check(allowed.returncode == 0, f"--allow-missing-music continue (code {allowed.returncode})")
        check("AVERTISSEMENT MUSIQUE WINDOWS" in allow_err, "bandeau d'avertissement sur stderr")
        check("BUILD DE DÉVELOPPEMENT" in allow_err, "bandeau marqué développement")
        check("Fichiers FLAC manquants :" in allow_err, "bandeau donne le nombre de manquants")
        check(ZIP.is_file(), "zip de développement produit malgré les FLAC manquants")

        print("=== développement : BF_ALLOW_MISSING_MUSIC=1 ===")
        env_allowed = run_pack(env={"BF_ALLOW_MISSING_MUSIC": "1"})
        check(env_allowed.returncode == 0, "BF_ALLOW_MISSING_MUSIC=1 continue")
        check("AVERTISSEMENT MUSIQUE WINDOWS" in (env_allowed.stderr or ""),
              "variable d'environnement affiche le bandeau")

        print("=== paquet complet strict ===")
        for path in watched:
            if path.exists():
                shutil.rmtree(path)
        payloads = write_complete_fixtures()
        complete = run_pack()
        if complete.stdout:
            print(complete.stdout)
        if complete.returncode != 0:
            print(complete.stderr, file=sys.stderr)
        check(complete.returncode == 0, f"paquet complet strict (code {complete.returncode})")
        check("AVERTISSEMENT MUSIQUE WINDOWS" not in (complete.stderr or ""),
              "paquet complet sans bandeau d'avertissement")
        if complete.returncode == 0:
            check_zip(payloads)
        else:
            check(False, "zip non inspecté : paquet complet a échoué")
        bin_dir = ROOT / "windows" / "build" / "bin"
        missing_bin = [rel for rel in payloads if not (bin_dir / rel).is_file() or (bin_dir / rel).stat().st_size <= 0]
        check(not missing_bin, f"cmake bin contient les {len(payloads)} FLAC")
    finally:
        for path, bak in backups.items():
            restore_dir(path, bak)

    print(f"RÉSULTAT test_pack_windows_music : {ok} OK, {fail} ÉCHEC")
    return 1 if fail else 0


if __name__ == "__main__":
    sys.exit(main())
