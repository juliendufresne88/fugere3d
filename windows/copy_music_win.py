#!/usr/bin/env python3
"""Copie music/ et music-v4/ à côté de BlocFugeur3D.exe, sous-dossiers compris."""
from __future__ import annotations

import os
import shutil
import sys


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


def main() -> int:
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
    return 0


if __name__ == "__main__":
    sys.exit(main())
