#!/bin/zsh
# Refait le Short YouTube de présentation (docs/video/short/script.md) : la vidéo 4K et sa couverture.
#
#   Scripts/short/make.sh --film            # filme une nouvelle prise, puis monte la vidéo et la couverture
#   Scripts/short/make.sh                   # remonte depuis la dernière prise (build/short/take)
#   Scripts/short/make.sh --stills 1.4,7,12 # images de contrôle seulement, zone sûre en rouge, dans build/short/stills
#
# Prérequis : Xcode, un simulateur nommé « iPhone 18 Pro » (son écran a la taille du cadre officiel). Rien d'autre :
# le montage n'utilise que les frameworks d'Apple.
set -euo pipefail
cd "$(dirname "$0")/../.."
TAKE=build/short/take
OUT=docs/video/short
BIN=build/short/bin/short4k

if [[ "${1:-}" == "--film" ]]; then python3 Scripts/short/film.py $TAKE; shift; fi
mkdir -p build/short/bin build/short/stills
swiftc -O -o $BIN Scripts/short/short4k.swift 2>/dev/null

if [[ "${1:-}" == "--stills" ]]; then
  $BIN build/short/stills/s.mp4 --take $TAKE --still "$2" --safe
  exit 0
fi
$BIN $OUT/minglezy-short-4k.mp4 --take $TAKE
$BIN $OUT/cover.mp4 --take $TAKE --cover $OUT/minglezy-short-4k-cover.png
