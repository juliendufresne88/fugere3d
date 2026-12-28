#!/usr/bin/env python3
"""Vérifie l'intégrité des assets audio-visuels versionnés de Bloc Fugère 3D.

Contrôle : voix MP3, WAV, textures story/, VFX CC0, manifeste dropin/.
Les lots macos/music, macos/music-v4 et Pong 3D.app sont optionnels (gitignore) :
avertissement par défaut, erreur avec --strict.
"""
from __future__ import annotations

import argparse
import json
import os
import struct
import sys
import wave
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent

VOICE_STEMS = {
    "hugo": {"intro": 3, "quip": 6},
    "maxime": {"intro": 2, "quip": 5},
    "sam": {"intro": 2, "quip": 6},
    "milou": {"intro": 2, "quip": 6},
    "owen": {"intro": 3, "quip": 6},
    "helene": {"intro": 3, "quip": 7, "over": 1},
}

SFX_WAVS = [
    "assets/audio/sfx/commun/game_over.wav",
    "assets/audio/sfx/commun/intro_cinematique_impact.wav",
    "assets/audio/sfx/commun/menu_clic.wav",
    "assets/audio/sfx/commun/menu_selection.wav",
    "assets/audio/sfx/commun/pause.wav",
    "assets/audio/sfx/commun/record_nouveau.wav",
    "assets/audio/sfx/commun/victoire.wav",
    "assets/audio/sfx/blocs/chute_hard_drop.wav",
    "assets/audio/sfx/blocs/combo_cascade.wav",
    "assets/audio/sfx/blocs/deplacement_bloc.wav",
    "assets/audio/sfx/blocs/effacement_ligne.wav",
    "assets/audio/sfx/blocs/fievre_combo.wav",
    "assets/audio/sfx/blocs/hold_reserve.wav",
    "assets/audio/sfx/blocs/montee_niveau.wav",
    "assets/audio/sfx/blocs/morph_piece.wav",
    "assets/audio/sfx/blocs/pouvoir_arc_en_ciel.wav",
    "assets/audio/sfx/blocs/pouvoir_bombe.wav",
    "assets/audio/sfx/blocs/pouvoir_perceuse.wav",
    "assets/audio/sfx/blocs/pouvoir_secousse.wav",
    "assets/audio/sfx/blocs/rotation_bloc.wav",
    "assets/audio/sfx/blocs/tetris_quatre_lignes.wav",
    "assets/audio/sfx/blocs/verrouillage_bloc.wav",
]

WAVS = [
    "macos/sounds/intro-guitar-note.wav",
    "macos/gilligan-assets/gilligan_bonk.wav",
    "macos/gilligan-assets/gilligan_fart_big.wav",
    "macos/gilligan-assets/gilligan_fart_small.wav",
    "macos/gilligan-assets/gilligan_jello.wav",
    "macos/gilligan-assets/gilligan_percussion.wav",
    "macos/gilligan-assets/gilligan_sand.wav",
    "macos/gilligan-assets/gilligan_sparkle.wav",
    "macos/gilligan-assets/gilligan_squeegee.wav",
    "macos/gilligan-assets/gilligan_transition.wav",
    "macos/gilligan-assets/gilligan_whoosh.wav",
    "macos/camera-gags-3d-assets/g3d_noir.wav",
    "macos/camera-gags-3d-assets/g3d_salete.wav",
]

DROPIN = {
    "megascans": ["albedo", "normal", "roughness", "extra"],
    "substance-jello": ["albedo", "normal", "roughness", "extra"],
    "productioncrate": ["fire-flipbook.png", "smoke-flipbook.png"],
}


class Report:
    def __init__(self) -> None:
        self.ok = 0
        self.warn = 0
        self.fail = 0

    def good(self, msg: str) -> None:
        self.ok += 1
        print(f"  OK     {msg}")

    def warning(self, msg: str) -> None:
        self.warn += 1
        print(f"  AVIS   {msg}")

    def error(self, msg: str) -> None:
        self.fail += 1
        print(f"  ÉCHEC  {msg}")


def jpeg_size(path: Path) -> tuple[int, int] | None:
    data = path.read_bytes()
    if data[:2] != b"\xff\xd8":
        return None
    i = 2
    while i < len(data) - 8:
        if data[i] != 0xFF:
            i += 1
            continue
        marker = data[i + 1]
        if marker in (0xC0, 0xC1, 0xC2, 0xC3, 0xC5, 0xC6, 0xC7, 0xC9, 0xCA, 0xCB, 0xCD, 0xCE, 0xCF):
            h, w = struct.unpack(">HH", data[i + 5 : i + 9])
            return w, h
        if marker in (0xD8, 0xD9, 0x01) or 0xD0 <= marker <= 0xD7:
            i += 2
            continue
        if i + 4 > len(data):
            return None
        seglen = struct.unpack(">H", data[i + 2 : i + 4])[0]
        i += 2 + seglen
    return None


def png_size(path: Path) -> tuple[int, int] | None:
    data = path.read_bytes()
    if data[:8] != b"\x89PNG\r\n\x1a\n" or len(data) < 24:
        return None
    w, h = struct.unpack(">II", data[16:24])
    return w, h


def image_size(path: Path) -> tuple[int, int] | None:
    suffix = path.suffix.lower()
    if suffix in {".jpg", ".jpeg"}:
        return jpeg_size(path)
    if suffix == ".png":
        return png_size(path)
    return None


def looks_like_mp3(path: Path) -> bool:
    data = path.read_bytes()[:16]
    if len(data) < 3:
        return False
    if data[:3] == b"ID3":
        return True
    return data[0] == 0xFF and (data[1] & 0xE0) == 0xE0


def dir_has_audio(path: Path) -> bool:
    if not path.is_dir():
        return False
    for ext in ("*.flac", "*.m4a", "*.mp3", "*.FLAC", "*.M4A", "*.MP3"):
        if next(path.rglob(ext), None) is not None:
            return True
    return False


def check_voices(rep: Report, root: Path) -> None:
    print("=== voix MP3 (macos/voices) ===")
    folder = root / "macos" / "voices"
    if not folder.is_dir():
        rep.error("dossier macos/voices absent")
        return
    expected = ["intro_narration.mp3"]
    for who, kinds in VOICE_STEMS.items():
        for kind, count in kinds.items():
            for i in range(count):
                expected.append(f"{who}_{kind}_{i}.mp3")
    present = {p.name for p in folder.glob("*.mp3")}
    for name in expected:
        path = folder / name
        if not path.is_file():
            # Repli AVSpeech côté App.swift : avis, pas échec bloquant.
            rep.warning(f"voix manquante {name} (repli synthèse vocale)")
            continue
        if path.stat().st_size < 1024:
            rep.error(f"{name} trop petit ({path.stat().st_size} octets)")
        elif not looks_like_mp3(path):
            rep.error(f"{name} n'est pas un MP3 lisible")
        else:
            rep.good(f"{name} ({path.stat().st_size} octets)")
    extra = sorted(present - set(expected))
    for name in extra:
        path = folder / name
        if looks_like_mp3(path) and path.stat().st_size >= 1024:
            rep.good(f"voix supplémentaire {name}")
        else:
            rep.error(f"voix supplémentaire illisible {name}")
    manifest = folder / "manifest_voix_fugere3d.json"
    if not manifest.is_file():
        rep.error("macos/voices/manifest_voix_fugere3d.json absent")
    else:
        try:
            meta = json.loads(manifest.read_text(encoding="utf-8"))
        except json.JSONDecodeError as exc:
            rep.error(f"manifest_voix_fugere3d.json illisible ({exc})")
        else:
            if int(meta.get("total_attendu", 0)) != 52:
                rep.error("manifeste voix : total_attendu != 52")
            else:
                rep.good("manifest_voix_fugere3d.json (52 clips)")


def check_wavs(rep: Report, root: Path) -> None:
    print("=== WAV ===")
    for rel in WAVS:
        path = root / rel
        if not path.is_file():
            rep.error(f"WAV absent : {rel}")
            continue
        try:
            with wave.open(str(path), "rb") as wav:
                frames = wav.getnframes()
                rate = wav.getframerate()
                ch = wav.getnchannels()
                width = wav.getsampwidth()
        except Exception as exc:  # noqa: BLE001 — diagnostic d'intégrité
            rep.error(f"{rel} illisible ({exc})")
            continue
        if frames <= 0 or rate <= 0 or ch <= 0 or width <= 0:
            rep.error(f"{rel} en-tête WAV vide")
        else:
            rep.good(f"{rel} {ch}ch {rate} Hz {frames} frames")


def check_sfx(rep: Report, root: Path) -> None:
    print("=== SFX WAV PCM (assets/audio/sfx) ===")
    manifest_path = root / "assets" / "audio" / "sfx" / "manifest_sfx.json"
    if not manifest_path.is_file():
        rep.error("assets/audio/sfx/manifest_sfx.json absent")
    else:
        try:
            meta = json.loads(manifest_path.read_text(encoding="utf-8"))
        except json.JSONDecodeError as exc:
            rep.error(f"manifest_sfx.json illisible ({exc})")
        else:
            n = len(meta.get("effets", []))
            if n != len(SFX_WAVS):
                rep.error(f"manifest_sfx.json : {n} effets (attendu {len(SFX_WAVS)})")
            else:
                studio = meta.get("studio", "")
                if studio and studio != "Krackhead Productions":
                    rep.error(f"manifest_sfx.json studio={studio}")
                else:
                    rep.good(f"manifest_sfx.json ({n} effets)")
    for rel in SFX_WAVS:
        path = root / rel
        if not path.is_file():
            rep.error(f"SFX absent : {rel}")
            continue
        try:
            with wave.open(str(path), "rb") as wav:
                frames = wav.getnframes()
                rate = wav.getframerate()
                ch = wav.getnchannels()
                width = wav.getsampwidth()
        except Exception as exc:  # noqa: BLE001 — diagnostic d'intégrité
            rep.error(f"{rel} illisible ({exc})")
            continue
        if width != 2 or rate != 44100 or ch != 2 or frames <= 0:
            rep.error(f"{rel} : {ch}ch {rate} Hz width={width} frames={frames} (attendu PCM 16 bits 44,1 kHz stéréo)")
        else:
            rep.good(f"{rel} {ch}ch {rate} Hz {frames} frames")


def check_story(rep: Report, root: Path) -> None:
    print("=== textures story/ (1024×1024) ===")
    folder = root / "macos" / "globe-assets" / "story"
    if not folder.is_dir():
        rep.error("dossier macos/globe-assets/story absent")
        return
    for i in range(10):
        for kind in ("diff", "nor"):
            name = f"{i:02d}_{kind}.jpg"
            path = folder / name
            if not path.is_file():
                rep.error(f"texture story manquante : {name}")
                continue
            size = jpeg_size(path)
            if size != (1024, 1024):
                rep.error(f"{name} : {size} (attendu 1024×1024)")
            else:
                rep.good(f"story/{name}")


def check_vfx(rep: Report, root: Path) -> None:
    print("=== VFX CC0 et dropin/ ===")
    manifest_path = root / "macos" / "vfx-assets" / "manifest.json"
    if not manifest_path.is_file():
        rep.error("macos/vfx-assets/manifest.json absent")
        return
    try:
        manifest = json.loads(manifest_path.read_text(encoding="utf-8"))
    except json.JSONDecodeError as exc:
        rep.error(f"manifest.json illisible ({exc})")
        return
    files: list[str] = []
    for slot in manifest.get("integrated_now", []):
        files.extend(slot.get("files", []))
    if not files:
        rep.error("manifest.json : aucun fichier CC0 listé")
    vfx_root = root / "macos" / "vfx-assets"
    for rel in files:
        path = vfx_root / rel
        if not path.is_file():
            rep.error(f"CC0 manquant : {rel}")
            continue
        size = image_size(path)
        if size is None:
            rep.error(f"CC0 illisible : {rel}")
            continue
        if rel.endswith("flipbook.png"):
            if size != (1280, 320):
                rep.error(f"{rel} : {size} (attendu 1280×320, 8×2)")
            else:
                rep.good(f"{rel} {size[0]}×{size[1]}")
        elif size[0] < 128 or size[1] < 128:
            rep.error(f"{rel} trop petit : {size}")
        else:
            rep.good(f"{rel} {size[0]}×{size[1]}")

    waiting = {item.get("id"): item for item in manifest.get("waiting_on_julien", [])}
    for slot_id, expected in DROPIN.items():
        folder = vfx_root / "dropin" / slot_id
        slot_json = folder / "SLOT.json"
        if not slot_json.is_file():
            rep.error(f"dropin/{slot_id}/SLOT.json absent")
            continue
        try:
            meta = json.loads(slot_json.read_text(encoding="utf-8"))
        except json.JSONDecodeError as exc:
            rep.error(f"dropin/{slot_id}/SLOT.json illisible ({exc})")
            continue
        if meta.get("id") != slot_id:
            rep.error(f"dropin/{slot_id}/SLOT.json id={meta.get('id')}")
        else:
            rep.good(f"dropin/{slot_id}/SLOT.json")
        if slot_id not in waiting:
            rep.warning(f"{slot_id} absent de waiting_on_julien")
        present = []
        if slot_id == "productioncrate":
            for name in expected:
                if (folder / name).is_file():
                    present.append(name)
        else:
            for stem in expected:
                for ext in (".png", ".jpg"):
                    if (folder / f"{stem}{ext}").is_file():
                        present.append(stem + ext)
                        break
        if present:
            rep.good(f"dropin/{slot_id} fichiers déposés : {', '.join(present)}")
        else:
            status = meta.get("status", "")
            if "attente" in status or slot_id in waiting:
                rep.good(f"dropin/{slot_id} en attente — repli CC0 / procédural")
            else:
                rep.warning(f"dropin/{slot_id} vide sans statut d'attente")


def check_optional(rep: Report, root: Path, strict: bool) -> None:
    print("=== lots optionnels (gitignore) ===")
    checks = [
        (root / "macos" / "music", "macos/music", "copier le lot v3 (FLAC/M4A/MP3) dans macos/music/"),
        (root / "macos" / "music-v4", "macos/music-v4", "copier le lot v4 dans macos/music-v4/"),
    ]
    for path, label, hint in checks:
        if dir_has_audio(path):
            n = sum(1 for p in path.rglob("*") if p.suffix.lower() in {".flac", ".m4a", ".mp3"})
            rep.good(f"{label} présent ({n} fichiers audio)")
        else:
            msg = f"{label} absent — {hint}"
            if strict:
                rep.error(msg)
            else:
                rep.warning(msg)
    pong = root / "macos" / "pong3d-embarque" / "Pong 3D.app" / "Contents" / "MacOS" / "Pong-3D"
    if pong.is_file():
        rep.good("Pong 3D.app embarqué présent")
    else:
        msg = "Pong 3D.app absent — lancer ./reembarquer-pong.sh (source ~/Pong3D/macos/wip/Pong 3D WIP.app)"
        if strict:
            rep.error(msg)
        else:
            rep.warning(msg)


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="Vérifie l'intégrité des assets Bloc Fugère 3D.")
    parser.add_argument("--strict", action="store_true", help="échoue aussi si musique ou Pong 3D manquent")
    parser.add_argument("--root", default=str(ROOT), help="racine du dépôt")
    args = parser.parse_args(argv)
    root = Path(args.root).resolve()
    if not (root / "macos" / "vfx-assets").is_dir():
        print(f"racine invalide : {root}", file=sys.stderr)
        return 2
    rep = Report()
    check_voices(rep, root)
    check_wavs(rep, root)
    check_sfx(rep, root)
    check_story(rep, root)
    check_vfx(rep, root)
    check_optional(rep, root, args.strict)
    print(f"RÉSULTAT : {rep.ok} OK, {rep.warn} avis, {rep.fail} échec")
    return 1 if rep.fail else 0


if __name__ == "__main__":
    sys.exit(main())
