#!/bin/bash
# Produit une vidéo d'aperçu de la fiche App Store (D166) : filme le simulateur pendant qu'un test d'interface conduit l'app,
# puis monte le résultat avec Scripts/make_preview.py.
#
#   Scripts/record_preview.sh a     # « Write it. Find it. »   -> docs/appstore/previews/en-US/preview-a.mp4
#   Scripts/record_preview.sh b     # « Make it yours »        -> docs/appstore/previews/en-US/preview-b.mp4
#
# Prérequis : un simulateur 6,9 pouces dont le nom contient « 18 Pro Max » (voir docs/APPSTORE.md), ffmpeg et Pillow. La langue du simulateur n'importe pas :
# l'app est lancée en anglais américain par ses propres arguments.
set -euo pipefail

case "${1:-}" in
  a) NAME=preview-a; TEST=testPreviewWriteItFindIt ;;
  b) NAME=preview-b; TEST=testPreviewMakeItYours ;;
  *) echo "usage : $0 a|b" >&2; exit 1 ;;
esac

cd "$(dirname "$0")/.."
DEVICE="${PREVIEW_DEVICE:-18 Pro Max}"
WORK="${PREVIEW_WORK:-$(mktemp -d)}"
OUT="docs/appstore/previews/en-US"
mkdir -p "$OUT" "$WORK"

UDID=$(xcrun simctl list devices available | grep -F "$DEVICE (" | head -1 | sed -E 's/.*\(([0-9A-F-]{36})\).*/\1/' || true)
[ -n "$UDID" ] || { echo "Aucun simulateur dont le nom contient « $DEVICE » (PREVIEW_DEVICE)" >&2; exit 1; }
xcrun simctl bootstatus "$UDID" -b >/dev/null
# L'heure commence à 9:40 : le passage à 9:41, pendant l'enregistrement, est le repère qui cale la vidéo sur la chronologie du test.
xcrun simctl status_bar "$UDID" override --time 9:40 --batteryState charged --batteryLevel 100 \
  --cellularMode active --cellularBars 4 --wifiBars 3

# Compiler d'abord : la compilation ne doit pas être dans le film.
xcodebuild build-for-testing -project Minglezy.xcodeproj -scheme Minglezy -destination "id=$UDID" \
  -derivedDataPath "$WORK/derived" -quiet

xcrun simctl io "$UDID" recordVideo --codec h264 --force "$WORK/raw.mov" &
RECORDER=$!
sleep 2
SYNC_BEFORE=$(python3 -c 'import time; print(f"{time.time():.3f}")')
xcrun simctl status_bar "$UDID" override --time 9:41
SYNC_AFTER=$(python3 -c 'import time; print(f"{time.time():.3f}")')
SYNC=$(python3 -c "print(f'{($SYNC_BEFORE + $SYNC_AFTER) / 2:.3f}')")
echo "$SYNC" > "$WORK/sync-epoch"   # pour remonter la vidéo sans refilmer : make_preview.py --sync-epoch $(cat sync-epoch)

PREVIEW_DIR="$WORK" TEST_RUNNER_PREVIEW_DIR="$WORK" xcodebuild test-without-building -project Minglezy.xcodeproj -scheme Minglezy \
  -destination "id=$UDID" -derivedDataPath "$WORK/derived" -only-testing:"MinglezyUITests/PreviewVideoTests/$TEST" -quiet \
  || { kill -INT "$RECORDER" 2>/dev/null || true; echo "Le test a échoué, voir $WORK" >&2; exit 1; }

kill -INT "$RECORDER"
wait "$RECORDER" 2>/dev/null || true

python3 Scripts/make_preview.py "$WORK/raw.mov" "$WORK/$NAME.json" "$OUT/$NAME.mp4" --sync-epoch "$SYNC" "${@:2}"
echo "Brut et chronologie gardés dans $WORK"
