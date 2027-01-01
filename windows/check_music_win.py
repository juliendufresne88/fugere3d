#!/usr/bin/env python3
"""Contrôle strict des FLAC attendus à côté de BlocFugeur3D.exe.

Catalogue (cœur + client Windows) :
  music/<tune>/NN-style-vN.flac          96 boucles v3
  music-v4/<tune>/NN-style-vN.flac       96 boucles v4
  music/NN-*.flac                        13 boucles plates héritées

Par défaut le contrôle est strict : un FLAC manquant ou vide fait échouer
le processus (code 1) et la liste des chemins manquants est écrite sur stderr.
--allow-missing-music (ou BF_ALLOW_MISSING_MUSIC=1) est réservé au développement :
le contrôle continue, avec un bandeau très visible sur stderr.
"""
from __future__ import annotations

import argparse
import os
import sys
from pathlib import Path

STYLE_SLUGS = [
    "puce",
    "guitare",
    "hip-hop",
    "country",
    "bluegrass",
    "disco",
    "funk",
    "punk",
    "classique",
    "hillbilly",
    "rockabilly",
    "disco-funk",
    "grunge",
    "folklore",
    "trance",
    "lo-fi",
    "rap",
    "metal",
    "black-metal",
    "speed-metal",
    "rnb",
    "blues",
    "jazz",
    "trip-hop",
]
TUNE_FOLDERS = ["korobeiniki", "fee-dragee"]
LEGACY_NAMES = [
    "01-guitare-electrique",
    "02-hip-hop",
    "03-country",
    "04-bluegrass",
    "05-disco",
    "06-funk",
    "07-punk",
    "08-classique",
    "09-hillbilly",
    "10-rockabilly",
    "11-disco-dance-funk",
    "12-grunge",
    "13-folklore",
]


def expected_flac_relpaths() -> list[str]:
    paths: list[str] = []
    for bank in ("music", "music-v4"):
        for tune in TUNE_FOLDERS:
            for index, slug in enumerate(STYLE_SLUGS, start=1):
                for variant in (1, 2):
                    paths.append(f"{bank}/{tune}/{index:02d}-{slug}-v{variant}.flac")
    for name in LEGACY_NAMES:
        paths.append(f"music/{name}.flac")
    return paths


def missing_flac(dest: Path) -> list[str]:
    missing: list[str] = []
    for rel in expected_flac_relpaths():
        path = dest / rel
        if not path.is_file() or path.stat().st_size <= 0:
            missing.append(rel)
    return missing


def allow_missing_from_env() -> bool:
    value = os.environ.get("BF_ALLOW_MISSING_MUSIC", "").strip().lower()
    return value in {"1", "true", "yes", "on"}


def warn_missing(missing: list[str], dest: Path) -> None:
    total = len(expected_flac_relpaths())
    banner = [
        "",
        "!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!",
        "!!  AVERTISSEMENT MUSIQUE WINDOWS — BUILD DE DÉVELOPPEMENT     !!",
        "!!  --allow-missing-music : le paquet continue sans le lot.    !!",
        f"!!  Fichiers FLAC manquants : {len(missing)} / {total}".ljust(63) + "!!",
        f"!!  Dossier contrôlé : {dest}".ljust(63) + "!!",
        "!!  Un paquet de release doit être STRICT et contenir tous    !!",
        "!!  les FLAC v3, v4 et hérités. Ne pas livrer ce zip.         !!",
        "!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!",
        "",
    ]
    print("\n".join(banner), file=sys.stderr)
    print("Fichiers FLAC manquants :", file=sys.stderr)
    for rel in missing:
        print(f"  - {rel}", file=sys.stderr)


def fail_missing(missing: list[str], dest: Path) -> None:
    total = len(expected_flac_relpaths())
    print(
        f"musique Windows incomplète : {len(missing)} FLAC manquant(s) sur {total} "
        f"dans {dest}",
        file=sys.stderr,
    )
    print("Fichiers FLAC manquants :", file=sys.stderr)
    for rel in missing:
        print(f"  - {rel}", file=sys.stderr)
    print(
        "Paquet strict : copier macos/music et macos/music-v4 "
        "(ou windows/music et windows/music-v4), "
        "ou relancer en développement avec --allow-missing-music.",
        file=sys.stderr,
    )


def verify_music(dest: str | Path, allow_missing: bool | None = None) -> int:
    dest_path = Path(dest)
    if allow_missing is None:
        allow_missing = allow_missing_from_env()
    missing = missing_flac(dest_path)
    if not missing:
        print(f"musique Windows complète : {len(expected_flac_relpaths())} FLAC dans {dest_path}")
        return 0
    if allow_missing:
        warn_missing(missing, dest_path)
        return 0
    fail_missing(missing, dest_path)
    return 1


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="Contrôle les FLAC du paquet Windows.")
    parser.add_argument("--dest", required=True, help="dossier de BlocFugeur3D.exe")
    parser.add_argument(
        "--allow-missing-music",
        action="store_true",
        help="développement seulement : avertir au lieu d'échouer",
    )
    args = parser.parse_args(argv)
    allow = args.allow_missing_music or allow_missing_from_env()
    return verify_music(args.dest, allow)


if __name__ == "__main__":
    sys.exit(main())
