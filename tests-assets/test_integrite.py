#!/usr/bin/env python3
"""Tests du vérificateur d'intégrité des assets (Linux / macOS, stdlib seulement)."""
from __future__ import annotations

import importlib.util
import subprocess
import sys
import tempfile
import wave
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
SCRIPT = ROOT / "macos" / "verifier-assets.py"
ok = fail = 0


def check(cond: bool, msg: str) -> None:
    global ok, fail
    print(("  OK     " if cond else "  ÉCHEC  ") + msg)
    ok += int(cond)
    fail += int(not cond)


def load_mod():
    spec = importlib.util.spec_from_file_location("verifier_assets", SCRIPT)
    mod = importlib.util.module_from_spec(spec)
    assert spec.loader is not None
    spec.loader.exec_module(mod)
    return mod


def write_wav(path: Path) -> None:
    with wave.open(str(path), "wb") as wav:
        wav.setnchannels(1)
        wav.setsampwidth(2)
        wav.setframerate(44100)
        wav.writeframes(b"\x00\x00" * 64)


def main() -> int:
    check(SCRIPT.is_file(), "macos/verifier-assets.py présent")
    proc = subprocess.run([sys.executable, str(SCRIPT)], cwd=ROOT, capture_output=True, text=True)
    print(proc.stdout)
    if proc.stderr:
        print(proc.stderr, file=sys.stderr)
    check(proc.returncode == 0, f"dépôt courant : code {proc.returncode} (attendu 0, avis autorisés)")
    check("RÉSULTAT :" in proc.stdout, "le vérificateur imprime un résumé")
    check("ÉCHEC" not in proc.stdout, "aucun échec bloquant sur les assets versionnés")
    check("dropin/megascans" in proc.stdout, "slots dropin audités")
    check("story/00_diff.jpg" in proc.stdout, "textures story contrôlées")
    check("macos/music" in proc.stdout, "lot musique optionnel diagnostiqué")
    check("assets/audio/sfx" in proc.stdout, "pack SFX WAV diagnostiqué")
    check("hugo_intro_0.mp3" in proc.stdout, "voix hugo_intro_0 présente")
    check("helene_over_0.mp3" in proc.stdout, "voix helene_over_0 présente")
    voices = list((ROOT / "macos" / "voices").glob("*.mp3"))
    check(len(voices) == 53, f"53 MP3 voix (52 + intro_narration), vu {len(voices)}")

    strict = subprocess.run([sys.executable, str(SCRIPT), "--strict"], cwd=ROOT, capture_output=True, text=True)
    music_missing = not (ROOT / "macos" / "music").is_dir()
    if music_missing:
        check(strict.returncode != 0, "--strict échoue si la musique gitignorée manque")
    else:
        check(True, "musique présente : --strict dépend des autres lots")

    mod = load_mod()
    with tempfile.TemporaryDirectory() as tmp:
        fake = Path(tmp)
        (fake / "macos" / "vfx-assets").mkdir(parents=True)
        rc = mod.main(["--root", str(fake)])
        check(rc == 1, "racine incomplète : le vérificateur échoue")

        wav = fake / "x.wav"
        write_wav(wav)
        with wave.open(str(wav), "rb") as handle:
            check(handle.getnframes() == 64, "WAV de fixture lisible")

        junk = fake / "bad.mp3"
        junk.write_bytes(b"not-an-mp3")
        check(not mod.looks_like_mp3(junk), "MP3 invalide détecté")
        good = ROOT / "macos" / "voices" / "intro_narration.mp3"
        check(mod.looks_like_mp3(good), "intro_narration.mp3 reconnu")
        story = ROOT / "macos" / "globe-assets" / "story" / "00_diff.jpg"
        check(mod.jpeg_size(story) == (1024, 1024), "story/00_diff.jpg en 1024×1024")
        fire = ROOT / "macos" / "vfx-assets" / "cc0" / "jangafx" / "simple-fire-flipbook.png"
        check(mod.png_size(fire) == (1280, 320), "flipbook feu 1280×320")

    print(f"RÉSULTAT tests-assets : {ok} OK, {fail} ÉCHEC")
    return 1 if fail else 0


if __name__ == "__main__":
    sys.exit(main())
