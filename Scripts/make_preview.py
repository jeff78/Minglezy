#!/usr/bin/env python3
"""Monte une vidéo d'aperçu de la fiche App Store (D166) à partir de l'enregistrement du simulateur.

    python3 Scripts/make_preview.py RAW.mov TIMELINE.json OUT.mp4 --stop-epoch 1789000000.5

- RAW.mov : l'enregistrement brut de `xcrun simctl io booted recordVideo` (1320 × 2868).
- TIMELINE.json : les moments écrits par `PreviewVideoTests` (début, légendes, badge, fin), en secondes depuis 1970.
- --sync-epoch : l'instant où `record_preview.sh` a fait passer l'heure de la barre d'état de 9:40 à 9:41. Ce changement se voit
  dans la vidéo : il cale le film sur la chronologie du test. (L'enregistreur n'écrit pas d'image tant que l'écran ne bouge pas,
  donc ni le début ni la fin du fichier ne donnent l'heure.)

Le montage rogne le film entre le début et la fin du parcours, accélère les moments marqués « speed » par le test (attentes sans
intérêt), pose chaque légende (et le badge des fonctions réservées aux
abonnés) avec un fondu, puis encode au format demandé par App Store Connect pour un iPhone 6,9 pouces :
886 × 1920, H.264, 30 images par seconde, avec une piste audio silencieuse (sans son), ou sans piste du tout avec --no-audio-track. À confirmer dans App Store Connect avant l'envoi.

Le brut de `simctl` n'a pas d'image quand l'écran ne bouge pas : le montage le met d'abord à 30 images par seconde, sinon une
attente immobile disparaîtrait du film.

Il faut Pillow pour dessiner les légendes (`python3 -m pip install pillow`) et ffmpeg pour le montage.
"""

import argparse
import json
import subprocess
import sys
import tempfile
from pathlib import Path

try:
    from PIL import Image, ImageChops, ImageDraw, ImageFont
except ImportError:
    sys.exit("Pillow est nécessaire : python3 -m pip install pillow")

WIDTH, HEIGHT = 886, 1920
FADE = 0.25
FONT_BOLD = "/System/Library/Fonts/Supplemental/Arial Rounded Bold.ttf"
FONT_TEXT = "/System/Library/Fonts/Supplemental/Arial Bold.ttf"


def font(path: str, size: int) -> ImageFont.FreeTypeFont:
    return ImageFont.truetype(path, size)


def wrap(draw: ImageDraw.ImageDraw, text: str, fnt: ImageFont.FreeTypeFont, width: int) -> list[str]:
    lines, line = [], ""
    for word in text.split():
        candidate = f"{line} {word}".strip()
        if draw.textlength(candidate, font=fnt) <= width or not line:
            line = candidate
        else:
            lines.append(line)
            line = word
    lines.append(line)
    return lines


def caption_image(text: str, badge: str, path: Path) -> int:
    """Dessine la légende : une pastille sombre translucide, le badge Plus dessous. Rend la hauteur de l'image."""
    scratch = ImageDraw.Draw(Image.new("RGBA", (1, 1)))
    fnt = font(FONT_BOLD, 52)
    lines = wrap(scratch, text, fnt, WIDTH - 200)
    line_height = 66
    pill_width = int(max(scratch.textlength(l, font=fnt) for l in lines)) + 90
    pill_height = line_height * len(lines) + 56
    badge_height = 64 if badge else 0
    gap = 18 if badge else 0
    total = pill_height + gap + badge_height
    image = Image.new("RGBA", (WIDTH, total), (0, 0, 0, 0))
    draw = ImageDraw.Draw(image)
    left = (WIDTH - pill_width) // 2
    draw.rounded_rectangle((left, 0, left + pill_width, pill_height), radius=pill_height // 2 if len(lines) == 1 else 44, fill=(12, 12, 24, 214))
    y = 28
    for line in lines:
        draw.text((WIDTH / 2, y + line_height / 2), line, font=fnt, fill=(255, 255, 255, 255), anchor="mm")
        y += line_height
    if badge:
        bfont = font(FONT_BOLD, 34)
        bw = int(scratch.textlength(badge, font=bfont)) + 64
        bl = (WIDTH - bw) // 2
        top = pill_height + gap
        draw.rounded_rectangle((bl, top, bl + bw, top + badge_height), radius=badge_height // 2, fill=(88, 86, 230, 240))
        draw.text((WIDTH / 2, top + badge_height / 2), badge, font=bfont, fill=(255, 255, 255, 255), anchor="mm")
    image.save(path)
    return total


def run(command: list[str]) -> str:
    result = subprocess.run(command, capture_output=True, text=True)
    if result.returncode != 0:
        sys.exit(f"{' '.join(command[:3])} a échoué :\n{result.stderr[-2000:]}")
    return result.stdout


def detect_sync(raw: str, tmp: Path) -> float:
    """Cherche, dans les premières secondes, le moment où l'heure de la barre d'état change (9:40 vers 9:41)."""
    frames = tmp / "sync"
    frames.mkdir()
    # La zone de l'heure, en haut à gauche d'une image de 1320 × 2868, à 10 images par seconde.
    run(["ffmpeg", "-hide_banner", "-loglevel", "error", "-i", raw, "-t", "20", "-vf", "fps=10,crop=300:90:110:50,format=gray",
         str(frames / "%04d.png")])
    previous = None
    for index, path in enumerate(sorted(frames.glob("*.png"))):
        current = Image.open(path).convert("L")
        if previous is not None:
            difference = ImageChops.difference(previous, current).point(lambda v: 255 if v > 70 else 0)
            if sum(1 for v in difference.getdata() if v) > 120:
                return index / 10
        previous = current
    sys.exit("Le repère de l'heure (9:40 vers 9:41) n'est pas dans les 20 premières secondes de la vidéo.")


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("raw")
    parser.add_argument("timeline")
    parser.add_argument("output")
    parser.add_argument("--sync-epoch", type=float, required=True)
    parser.add_argument("--sync-video", type=float, help="seconde du repère dans la vidéo, si on la connaît déjà")
    parser.add_argument("--no-audio-track", action="store_true", help="aucune piste audio, au lieu d'une piste silencieuse")
    parser.add_argument("--lead", type=float, default=0.15, help="secondes gardées avant le début du parcours")
    parser.add_argument("--tail", type=float, default=0.4, help="secondes gardées après la fin du parcours")
    parser.add_argument("--caption-y", type=float, default=0.80, help="position verticale de la légende, de 0 (haut) à 1 (bas)")
    args = parser.parse_args()

    events = json.loads(Path(args.timeline).read_text())
    duration = float(run(["ffprobe", "-v", "error", "-show_entries", "format=duration", "-of", "csv=p=0", args.raw]).strip())

    with tempfile.TemporaryDirectory() as folder:
        sync_video = args.sync_video if args.sync_video is not None else detect_sync(args.raw, Path(folder))
    print(f"Repère de l'heure vu à {sync_video:.1f} s dans la vidéo")

    def position(epoch: float) -> float:
        return sync_video + (epoch - args.sync_epoch)

    start = next(e["t"] for e in events if e["kind"] == "start")
    end = next(e["t"] for e in events if e["kind"] == "end")
    clip_from = max(0.0, position(start) - args.lead)
    clip_to = min(duration, position(end) + args.tail)

    # Les passages à vitesse changée : (début, fin, facteur), en secondes de la vidéo brute, dans le clip.
    speeds = []
    for index, event in enumerate(events):
        if event["kind"] != "speed":
            continue
        until = next((e["t"] for e in events[index + 1 :] if e["kind"] in ("speed", "end")), end)
        factor = float(event["text"])
        if factor != 1:
            speeds.append((max(clip_from, position(event["t"])), min(clip_to, position(until)), factor))
    segments, cursor = [], clip_from
    for begin, until, factor in speeds:
        if begin > cursor:
            segments.append((cursor, begin, 1.0))
        segments.append((begin, until, factor))
        cursor = until
    if cursor < clip_to:
        segments.append((cursor, clip_to, 1.0))

    def retime(raw_seconds: float) -> float:
        """Le temps du film monté pour un instant de la vidéo brute."""
        result = 0.0
        for begin, until, factor in segments:
            if raw_seconds >= until:
                result += (until - begin) / factor
            elif raw_seconds > begin:
                result += (raw_seconds - begin) / factor
        return result

    length = retime(clip_to)
    total = length
    if not 15 <= total <= 30:
        print(f"Attention : la vidéo dure {total:.1f} s, App Store Connect veut de 15 à 30 s.", file=sys.stderr)

    # Une légende dure jusqu'à la suivante ou à la fin. Son badge est l'événement « badge » qui la suit.
    captions = []
    for index, event in enumerate(events):
        if event["kind"] != "caption":
            continue
        badge = next((e["text"] for e in events[index + 1 :] if e["kind"] == "badge"), "")
        until = next((e["t"] for e in events[index + 1 :] if e["kind"] in ("caption", "end")), end)
        captions.append((event["text"], badge, retime(position(event["t"])), retime(position(until))))

    with tempfile.TemporaryDirectory() as folder:
        tmp = Path(folder)
        inputs = ["-i", args.raw]
        count = len(segments)
        filters = [f"[0:v]fps=30,split={count}" + "".join(f"[s{i}]" for i in range(count))]
        for i, (begin, until, factor) in enumerate(segments):
            filters.append(f"[s{i}]trim=start={begin:.3f}:end={until:.3f},setpts=(PTS-STARTPTS)/{factor}[t{i}]")
        filters.append(
            "".join(f"[t{i}]" for i in range(count))
            + f"concat=n={count}:v=1:a=0,scale={WIDTH}:{HEIGHT}:flags=lanczos,format=yuv420p[base0]"
        )
        last = "base0"
        for index, (text, badge, begin, until) in enumerate(captions, start=1):
            png = tmp / f"caption{index}.png"
            height = caption_image(text, badge, png)
            begin = max(0.0, begin)
            until = min(length, until)
            inputs += ["-loop", "1", "-framerate", "30", "-t", f"{until - begin:.3f}", "-i", str(png)]
            filters.append(
                f"[{index}:v]format=rgba,fade=t=in:st=0:d={FADE}:alpha=1,fade=t=out:st={max(0.0, until - begin - FADE):.3f}:d={FADE}:alpha=1,"
                f"setpts=PTS+{begin:.3f}/TB[cap{index}]"
            )
            y = int(HEIGHT * args.caption_y - height / 2)
            filters.append(f"[{last}][cap{index}]overlay=x=0:y={y}:eof_action=pass[base{index}]")
            last = f"base{index}"

        filters.append(f"[{last}]null[video]")
        audio = [] if args.no_audio_track else ["-f", "lavfi", "-t", f"{total:.3f}", "-i", "anullsrc=channel_layout=stereo:sample_rate=48000"]
        audio_map = [] if args.no_audio_track else ["-map", f"{len(captions) + 1}:a", "-c:a", "aac", "-b:a", "256k", "-ar", "48000", "-shortest"]

        run(
            ["ffmpeg", "-y", "-hide_banner", "-loglevel", "error", *inputs, *audio, "-filter_complex", ";".join(filters), "-map", "[video]",
             *audio_map, "-c:v", "libx264", "-profile:v", "high", "-level:v", "4.0", "-b:v", "11M", "-minrate", "11M", "-maxrate", "11M",
             "-bufsize", "11M", "-x264-params", "nal-hrd=cbr", "-pix_fmt", "yuv420p", "-r", "30", "-movflags", "+faststart", args.output]
        )
    print(f"{args.output} : {total:.1f} s, {WIDTH} × {HEIGHT}")


if __name__ == "__main__":
    main()
