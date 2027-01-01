#!/usr/bin/env python3
"""Copie music/ et music-v4/ à côté de BlocFugeur3D.exe, puis contrôle les FLAC.

Par défaut le contrôle est strict. --allow-missing-music ou
BF_ALLOW_MISSING_MUSIC=1 autorise un build de développement incomplet.
"""
from __future__ import annotations

import os
import shutil
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
if str(HERE) not in sys.path:
    sys.path.insert(0, str(HERE))

from check_music_win import allow_missing_from_env, verify_music  # noqa: E402


def copy_tree(src: str, dst: str) -> None:
    if not os.path.isdir(src):
        return
    os.makedirs(dst, exist_ok=True)
    for dirpath, _dirnames, filenames in os.walk(src):
        rel = os.path.relpath(dirpath, src)
        target = dst if rel == "." else os.path.join(dst, rel)
        os.makedirs(target, exist_ok=True)
        for name in filenames:
            shutil.copy2(os.path.join(dirpath, name), os.path.join(target, name))


def main(argv: list[str] | None = None) -> int:
    args = list(sys.argv[1:] if argv is None else argv)
    allow = allow_missing_from_env()
    if "--allow-missing-music" in args:
        allow = True
        args = [a for a in args if a != "--allow-missing-music"]
    if args:
        print("usage : copy_music_win.py [--allow-missing-music]", file=sys.stderr)
        return 2
    root = os.environ.get("BF_ROOT")
    dest = os.environ.get("BF_DEST")
    if not root or not dest:
        print("BF_ROOT et BF_DEST requis", file=sys.stderr)
        return 2
    pairs = [
        (os.path.join(root, "macos", "music"), os.path.join(dest, "music")),
        (os.path.join(root, "windows", "music"), os.path.join(dest, "music")),
        (os.path.join(root, "macos", "music-v4"), os.path.join(dest, "music-v4")),
        (os.path.join(root, "windows", "music-v4"), os.path.join(dest, "music-v4")),
    ]
    for src, dst in pairs:
        copy_tree(src, dst)
    return verify_music(dest, allow)


if __name__ == "__main__":
    sys.exit(main())
