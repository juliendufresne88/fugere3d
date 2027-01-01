#!/usr/bin/env python3
"""Vérifie que le paquet Windows embarque la musique fichier du client.

Le client Windows (music_file_win.c) cherche, à côté de BlocFugeur3D.exe :
  music/<tune>/NN-style-vN.{flac,m4a,mp3,wav}
  music/NN-*.{flac,m4a,mp3,wav}          (lot plat hérité)
  music-v4/<tune>/NN-style-vN.{flac,m4a,mp3,wav}

Les lots lourds macos/music et macos/music-v4 sont hors Git. Ce test pose
des fichiers non vides aux chemins du catalogue, lance pack-windows.sh,
puis inspecte dist/Bloc-Fugere-3D-win64.zip. Il contrôle aussi que
l'installateur Inno Setup liste ces mêmes chemins dans [Files].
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
ZIP = ROOT / "dist" / "Bloc-Fugere-3D-win64.zip"
STAGE_PREFIX = "Bloc-Fugere-3D-win64/"

# Échantillon représentatif : v3 imbriqué, héritage plat, v4, extensions Windows.
FIXTURES = {
    "macos/music/korobeiniki/01-puce-v1.flac": b"BF-MUS-V3-KORO-FLAC",
    "macos/music/fee-dragee/03-hip-hop-v2.m4a": b"BF-MUS-V3-FEE-M4A",
    "macos/music/01-guitare-electrique.wav": b"BF-MUS-LEGACY-WAV",
    "macos/music/02-hip-hop.mp3": b"BF-MUS-LEGACY-MP3",
    "macos/music-v4/korobeiniki/02-guitare-v1.mp3": b"BF-MUS-V4-KORO-MP3",
    "macos/music-v4/fee-dragee/24-trip-hop-v2.flac": b"BF-MUS-V4-FEE-FLAC",
    "windows/music-v4/korobeiniki/16-lo-fi-v1.wav": b"BF-MUS-V4-WIN-WAV",
}

# Chemin dans le zip = chemin relatif à l'exe.
EXPECTED_ZIP = {
    "music/korobeiniki/01-puce-v1.flac": b"BF-MUS-V3-KORO-FLAC",
    "music/fee-dragee/03-hip-hop-v2.m4a": b"BF-MUS-V3-FEE-M4A",
    "music/01-guitare-electrique.wav": b"BF-MUS-LEGACY-WAV",
    "music/02-hip-hop.mp3": b"BF-MUS-LEGACY-MP3",
    "music-v4/korobeiniki/02-guitare-v1.mp3": b"BF-MUS-V4-KORO-MP3",
    "music-v4/fee-dragee/24-trip-hop-v2.flac": b"BF-MUS-V4-FEE-FLAC",
    "music-v4/korobeiniki/16-lo-fi-v1.wav": b"BF-MUS-V4-WIN-WAV",
}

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


def write_fixtures() -> None:
    for rel, payload in FIXTURES.items():
        dest = ROOT / rel
        dest.parent.mkdir(parents=True, exist_ok=True)
        dest.write_bytes(payload)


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


def check_zip() -> None:
    print("=== zip pack-windows.sh ===")
    check(ZIP.is_file(), f"archive {ZIP.relative_to(ROOT)} produite")
    if not ZIP.is_file():
        return
    with zipfile.ZipFile(ZIP) as zf:
        names = set(zf.namelist())
        for rel, payload in EXPECTED_ZIP.items():
            member = STAGE_PREFIX + rel
            present = member in names
            check(present, f"zip contient {rel}")
            if not present:
                continue
            data = zf.read(member)
            check(len(data) > 0, f"{rel} n'est pas vide ({len(data)} octets)")
            check(data == payload, f"{rel} contenu intact")
            check("/" in rel or rel.startswith("music"), f"{rel} au chemin relatif à l'exe")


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
        write_fixtures()
        if ZIP.exists():
            ZIP.unlink()
        print("=== pack-windows.sh ===")
        proc = subprocess.run(
            ["bash", str(PACK)],
            cwd=ROOT,
            capture_output=True,
            text=True,
        )
        if proc.stdout:
            print(proc.stdout)
        if proc.returncode != 0:
            print(proc.stderr, file=sys.stderr)
        check(proc.returncode == 0, f"pack-windows.sh code {proc.returncode}")
        if proc.returncode == 0:
            check_zip()
        else:
            check(False, "zip non inspecté : pack-windows.sh a échoué")
        bin_dir = ROOT / "windows" / "build" / "bin"
        for rel, payload in EXPECTED_ZIP.items():
            built = bin_dir / rel
            check(built.is_file() and built.stat().st_size > 0, f"cmake bin contient {rel}")
            if built.is_file():
                check(built.read_bytes() == payload, f"cmake bin {rel} contenu intact")
    finally:
        for path, bak in backups.items():
            restore_dir(path, bak)

    print(f"RÉSULTAT test_pack_windows_music : {ok} OK, {fail} ÉCHEC")
    return 1 if fail else 0


if __name__ == "__main__":
    sys.exit(main())
