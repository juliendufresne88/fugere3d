#!/bin/bash
cd ~/TetrisGilligan/contrib/personnages/v3.2
echo "== SHA archive =="
shasum -a 256 tetris-gilligan-personnages-v3.2.tar.gz
echo "== Extraction (-k, sans écrasement) =="
tar -xkvzf tetris-gilligan-personnages-v3.2.tar.gz
echo "== Vérification MANIFEST =="
shasum -a 256 -c MANIFEST.sha256 > .verif.txt 2>&1; echo "code=$?" >> .verif.txt
cat .verif.txt
echo "TERMINE" > .done
