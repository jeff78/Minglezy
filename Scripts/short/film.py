#!/usr/bin/env python3
"""Filme la prise du Short YouTube (docs/video/short/script.md) sur un simulateur iPhone 18 Pro.

    python3 Scripts/short/film.py TAKE_DIR             # filme, puis analyse
    python3 Scripts/short/film.py TAKE_DIR --analyze   # refait seulement l'analyse de la dernière prise

Compile l'app et les tests, filme l'écran pendant que `PreviewVideoTests/testShortPresentation` conduit l'app, puis écrit
dans TAKE_DIR ce que lit le monteur (`Scripts/short/short4k.swift`) :

- recording.mp4, l'enregistrement brut de `simctl` (1206 x 2622, la taille de l'écran du cadre officiel de l'iPhone 18 Pro) ;
- markers.txt, les repères du test (temps du film, nom de la scène), tirés de short.json et calés sur deux passages de
  l'heure de la barre d'état, 9:40 à 9:41 au début et 9:41 à 9:42 à la fin ;
- recstart.txt, 0 (les repères sont déjà en temps du film) ;
- frames.tsv, l'écart entre deux images (`framedump`), pour raccourcir les moments où rien ne bouge.

Le simulateur est choisi par PREVIEW_DEVICE (par défaut « iPhone 18 Pro », pas le Max : son écran a une autre taille).
"""

import json
import os
import re
import signal
import subprocess
import sys
import threading
import time
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
TOOLS = ROOT / "Scripts" / "short"


def simulator(name):
    out = subprocess.run(["xcrun", "simctl", "list", "devices", "available"], capture_output=True, text=True).stdout
    for line in out.splitlines():
        m = re.match(rf"\s*{re.escape(name)} \(([0-9A-F-]{{36}})\)", line)
        if m:
            return m.group(1)
    sys.exit(f"Aucun simulateur nommé « {name} » (PREVIEW_DEVICE)")


def clock_change(video, start, length, label, after=None):
    """Temps de la première image où le haut de l'écran, là où est l'heure de la barre d'état (en haut à gauche d'un écran
    de 1206 x 2622), a changé, entre `start` et `start + length` secondes, et pas avant `after`. Les images sont lues à leur
    propre horodatage : simctl n'en écrit que quand l'écran bouge, la fenêtre doit donc commencer assez tôt pour contenir
    l'image d'avant le changement."""
    w, h = 240, 80
    times = subprocess.run(["ffprobe", "-v", "error", "-select_streams", "v", "-read_intervals", f"{start}%+{length}",
                            "-show_entries", "frame=pts_time", "-of", "csv=p=0", str(video)],
                           capture_output=True, text=True, check=True).stdout.split()
    times = [float(t.strip(",")) for t in times if t.strip(",")]
    times = [t for t in times if t >= start - 1e-6]
    raw = subprocess.run(["ffmpeg", "-v", "error", "-ss", str(start), "-t", str(length), "-i", str(video), "-fps_mode",
                          "passthrough", "-vf", f"crop={w}:{h}:90:40,format=gray", "-f", "rawvideo", "-"],
                         capture_output=True, check=True).stdout
    frames = [raw[i:i + w * h] for i in range(0, len(raw), w * h)]
    for i in range(1, min(len(frames), len(times))):
        if after is not None and times[i] < after:
            continue
        changed = sum(1 for a, b in zip(frames[i - 1], frames[i]) if abs(a - b) > 70)
        if changed > 60:
            return times[i]
    sys.exit(f"le passage de l'heure ({label}) n'est pas entre {start:.0f} et {start + length:.0f} s du film")


def main():
    if len(sys.argv) not in (2, 3):
        sys.exit(__doc__)
    take = Path(sys.argv[1]).resolve()
    if sys.argv[2:] == ["--analyze"]:
        analyze(take)
        return
    take.mkdir(parents=True, exist_ok=True)
    for old in ["markers.txt", "short.json", "recording.mp4", "frames.tsv", "recstart.txt"]:
        (take / old).unlink(missing_ok=True)
    udid = simulator(os.environ.get("PREVIEW_DEVICE", "iPhone 18 Pro"))
    derived = take / "derived"

    subprocess.run(["xcrun", "simctl", "boot", udid], capture_output=True)
    subprocess.run(["xcrun", "simctl", "bootstatus", udid, "-b"], check=True, capture_output=True)
    # Le clavier de l'iPhone à l'écran, comme sur un vrai iPhone, et en anglais américain comme l'app (le clavier est celui
    # du système, pas de l'app) : ce simulateur se souvenait d'un clavier matériel et cachait le sien. Ces réglages ne
    # touchent que ce simulateur, et le redémarrage les fait prendre.
    def spawn(*command):
        subprocess.run(["xcrun", "simctl", "spawn", udid, "defaults", "write", *command], check=True)
    for key in ["AutomaticMinimizationEnabled", "HardwareKeyboardLastSeen"]:
        spawn("com.apple.keyboard.preferences", key, "-bool", "false")
    spawn("-g", "AppleKeyboards", "-array", "en_US@sw=QWERTY;hw=Automatic", "emoji@sw=Emoji")
    spawn("com.apple.keyboard.preferences", "KeyboardsCurrentAndNext", "-array", "en_US@sw=QWERTY;hw=Automatic")
    spawn("com.apple.keyboard.preferences", "KeyboardLastUsed", "en_US@sw=QWERTY;hw=Automatic")
    subprocess.run(["xcrun", "simctl", "shutdown", udid], check=True)
    subprocess.run(["xcrun", "simctl", "boot", udid], check=True)
    subprocess.run(["xcrun", "simctl", "bootstatus", udid, "-b"], check=True, capture_output=True)
    # L'heure commence à 9:40. Son passage à 9:41 pendant l'enregistrement cale la prise sur l'horloge du Mac (D166) :
    # l'annonce « Recording started » de simctl arrive avec un retard variable.
    subprocess.run(["xcrun", "simctl", "status_bar", udid, "override", "--time", "9:40", "--batteryState", "charged",
                    "--batteryLevel", "100", "--cellularMode", "active", "--cellularBars", "4", "--wifiBars", "3"], check=True)

    print("compilation")
    subprocess.run(["xcodebuild", "build-for-testing", "-project", str(ROOT / "Minglezy.xcodeproj"), "-scheme", "Minglezy",
                    "-destination", f"id={udid}", "-derivedDataPath", str(derived), "-quiet"], check=True)

    rec = subprocess.Popen(["xcrun", "simctl", "io", udid, "recordVideo", "--codec=h264", "--force",
                            str(take / "recording.mp4")], stderr=subprocess.PIPE, text=True)
    started = None
    for line in rec.stderr:
        if "Recording started" in line:
            started = time.time()
            break
    if started is None:
        sys.exit("l'enregistrement n'a pas démarré")
    threading.Thread(target=lambda: [None for _ in rec.stderr], daemon=True).start()
    time.sleep(2)
    before = time.time()
    subprocess.run(["xcrun", "simctl", "status_bar", udid, "override", "--time", "9:41"], check=True)
    sync_epoch = (before + time.time()) / 2

    print("prise")
    env = dict(os.environ, TEST_RUNNER_PREVIEW_DIR=str(take))
    with open(take / "test.log", "w") as log:
        test = subprocess.Popen(["xcodebuild", "test-without-building", "-project", str(ROOT / "Minglezy.xcodeproj"),
                                 "-scheme", "Minglezy", "-destination", f"id={udid}", "-derivedDataPath", str(derived),
                                 "-only-testing:MinglezyUITests/PreviewVideoTests/testShortPresentation"],
                                env=env, stdout=log, stderr=subprocess.STDOUT)
        try:
            test.wait(timeout=float(os.environ.get("FILM_TIMEOUT", "420")))
        except subprocess.TimeoutExpired:
            test.kill()
            test.wait()
    # Second repère, après le test : 9:41 passe à 9:42. Il contrôle le premier (un repère de début mal lu décalait tout le
    # film de deux secondes) et corrige un écart d'horloge entre le film et le Mac s'il y en avait un (aucun mesuré le
    # 18 novembre 2026).
    time.sleep(1)
    before = time.time()
    subprocess.run(["xcrun", "simctl", "status_bar", udid, "override", "--time", "9:42"], check=True)
    end_epoch = (before + time.time()) / 2
    time.sleep(1.5)
    rec.send_signal(signal.SIGINT)
    rec.wait(timeout=60)
    if test.returncode != 0:
        sys.exit(f"le test a échoué, voir {take / 'test.log'}")
    (take / "sync.json").write_text(json.dumps({"start": sync_epoch, "end": end_epoch}))
    analyze(take)


def analyze(take):
    """Cale les repères du test sur le film (sync.json, short.json, recording.mp4) et mesure les écarts entre images.
    Se relance seule, sans refilmer : python3 Scripts/short/film.py TAKE_DIR --analyze"""
    sync = json.loads((take / "sync.json").read_text())
    sync_epoch, end_epoch = sync["start"], sync["end"]
    video = take / "recording.mp4"
    duration = float(subprocess.run(["ffprobe", "-v", "error", "-show_entries", "format=duration", "-of", "csv=p=0",
                                     str(video)], capture_output=True, text=True, check=True).stdout)
    sync_video = clock_change(video, 0, 20, "9:40 à 9:41")
    # Le passage à 9:42 est cherché autour de l'heure attendue : avant lui, l'app se ferme et l'écran d'accueil change
    # aussi le haut de l'écran. Après le test, simctl n'écrit plus d'image tant que rien ne bouge : la lecture commence
    # bien plus tôt, pour avoir l'image d'avant.
    expected = sync_video + (end_epoch - sync_epoch)
    end_video = clock_change(video, max(0, expected - 40), min(42, duration - max(0, expected - 40)), "9:41 à 9:42",
                             after=expected - 2)
    rate = (end_video - sync_video) / (end_epoch - sync_epoch)
    print(f"heure vue à {sync_video:.3f} s puis {end_video:.3f} s dans le film, horloge du film ×{rate:.4f}")
    if abs(rate - 1) > 0.005:
        sys.exit("les deux repères de l'heure ne s'accordent pas : un des deux est mal lu, voir les images du film")

    def video_time(epoch):
        return sync_video + (epoch - sync_epoch) * rate

    # Les repères sont écrits en temps du film : recstart.txt vaut 0.
    (take / "recstart.txt").write_text("0")
    events = json.loads((take / "short.json").read_text())
    lines = []
    for e in events:
        if e["kind"] == "scene":
            lines.append(f"{video_time(e['t']):.4f}\t{e['text']}")
        elif e["kind"] in ("start", "end"):
            lines.append(f"{video_time(e['t']):.4f}\t{e['kind']}")
    (take / "markers.txt").write_text("\n".join(lines) + "\n")

    framedump = take / "framedump"
    subprocess.run(["swiftc", "-O", "-o", str(framedump), str(TOOLS / "framedump.swift")], check=True)
    with open(take / "frames.tsv", "w") as out:
        subprocess.run([str(framedump), str(take / "recording.mp4")], stdout=out, check=True)
    print(f"prise écrite dans {take}")


if __name__ == "__main__":
    main()
