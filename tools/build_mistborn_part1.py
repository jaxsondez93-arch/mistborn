#!/usr/bin/env python3
"""Render three local Part 1 editions with Piper, original diagrams, and FFmpeg."""

import argparse
import io
import json
import math
import re
import subprocess
import tempfile
import textwrap
import wave
from dataclasses import dataclass
from functools import lru_cache
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont
from piper_tts import PiperVoice, SynthesisConfig

ROOT = Path(__file__).resolve().parents[1]
PHYSICS = ROOT / 'docs' / 'physics'
NARRATION = PHYSICS / 'youtube' / 'narration'
OUTPUT = ROOT / 'artifacts' / 'video' / 'part-1'
BG, PANEL, LINE = '#101b2a', '#203346', '#456678'
INK, DIM, GOLD, MINT = '#f2f6fa', '#b5cbd8', '#f5ba74', '#64e2d6'
EDITIONS = {
    'technical': ('Technical edition', 3600, ('technical-01', 'technical-02', 'technical-03'), 6500),
    'plain': ('Plain-English edition', 900, ('plain-language',), 1450),
    'short': ('YouTube Short', 54, ('short',), 80),
}
CARDS = {
    'intro': ('UNOFFICIAL PHYSICS DEVLOG', ('Game rule', 'Engine record', 'What it proves'), 'Part 1 · Godot / Jolt'),
    'modes': ('THREE MODEL BOUNDARIES', ('Live sandbox', 'Godot benchmarks', 'Python reference'), 'Do not transfer gates between models.'),
    'evidence': ('TAG THE EVIDENCE', ('A · state or command', 'B · solver estimate', 'C · reconstruction', 'D · independent prediction'), 'Pick the reference before the run.'),
    'force': ('REQUEST → ROW → RESPONSE', ('Range + direction', 'Speed fade + fuel', 'Impulse + Jolt dynamics'), 'Newton (N) × second (s) = N·s'),
    'anchors': ('ONE INPUT / DIFFERENT SUPPORT', ('Free coin', 'Floor-supported block', 'Fixed anchor'), 'Ground and bolts can carry reaction impulse.'),
    'energy': ('MECHANICAL LEDGER', ('Translation + spin', 'Gravitational potential', 'External work + contacts'), 'Unidentified residual is not measured heat.'),
    'hover': ('VERTICAL VELOCITY ASSIST', ('Two eligible anchors', 'Weight minus damping', 'No height setpoint'), 'Velocity can settle at a new altitude.'),
    'clock': ('WHICH CLOCK CHANGED?', ('World physics time', 'Local observer clock', 'Atium: global scale'), 'A local observer crossing adds no mechanical kick.'),
    'checks': ('COMPARE MATCHED ELAPSED TIME', ('120 Hz: 1/120 s', '240 Hz: 1/240 s', 'Keep the original failures'), 'An authored impulse is not a contact measurement.'),
    'roadmap': ('PART 2 / SUPPORT FIRST', ('Sticking', 'Sliding', 'Lift-off'), 'Preserve traces and decide the recoil-couple rule.'),
    'tools': ('THE NO-SUBSCRIPTION WORKFLOW', ('Original diagrams', 'Offline Piper narration', 'FFmpeg + script captions'), 'Never generate footage and call it evidence.'),
}
FIGURES = {'launch': 'contact-traces', 'contact': 'contact-traces', 'fuel': 'depletion', 'torque': 'push-recoil'}
MOTION = {
    'launch': ('free-launch-and-contact', '0', '5'),
    'contact': ('free-launch-and-contact', '5', '6'),
    'fuel': ('fuel-depletion', '0', '9'),
}


@dataclass(frozen=True)
class Scene:
    title: str
    key: str
    bullets: tuple[str, ...]
    speech: str


def scenes_from(stem):
    path = NARRATION / f'{stem}.md'
    sections = re.split(r'^## +', path.read_text(encoding='utf-8'), flags=re.M)[1:]
    scenes = []
    for section in sections:
        title, key, bullets, speech = section.strip().split('\n', 3)
        if not key.startswith('Illustration: ') or not bullets.startswith('On screen: '):
            raise ValueError(f'Invalid scene metadata in {path.name}: {title}')
        key = key.removeprefix('Illustration: ').strip()
        if key not in CARDS and key not in FIGURES:
            raise ValueError(f'Unknown illustration {key!r} in {path.name}')
        scenes.append(Scene(title.strip(), key, tuple(s.strip() for s in bullets.removeprefix('On screen: ').split('|')),
                            ' '.join(speech.split())))
    if not scenes:
        raise ValueError(f'No scenes in {path}')
    return scenes


def caption_parts(sentence):
    lines = textwrap.wrap(sentence, width=42, break_long_words=False, break_on_hyphens=False)
    return ['\n'.join(lines[i:i + 2]) for i in range(0, len(lines), 2)]


def narrate(voice, scenes, wav_path, vertical):
    rate = voice.config.sample_rate
    config = SynthesisConfig(length_scale=1.40 if vertical else 1.42, volume=0.65)
    cursor = 0
    starts, cues = [], []
    with wave.open(str(wav_path), 'wb') as wav:
        wav.setparams((1, 2, rate, 0, 'NONE', 'not compressed'))

        def pause(seconds):
            nonlocal cursor
            samples = round(rate * seconds)
            wav.writeframesraw(bytes(2 * samples))
            cursor += samples

        pause(0.12)
        for scene in scenes:
            starts.append(cursor / rate)
            for sentence in re.split(r'(?<=[.!?])\s+', scene.speech):
                begin = cursor
                for chunk in voice.synthesize(sentence, syn_config=config):
                    if (chunk.sample_rate, chunk.sample_width, chunk.sample_channels) != (rate, 2, 1):
                        raise ValueError('Inconsistent Piper output format')
                    pcm = chunk.audio_int16_bytes
                    wav.writeframesraw(pcm)
                    cursor += len(pcm) // 2
                pieces = caption_parts(sentence)
                weight = sum(len(part) for part in pieces)
                offset = 0
                for part in pieces:
                    lo = (begin + (cursor - begin) * offset / weight) / rate
                    offset += len(part)
                    hi = (begin + (cursor - begin) * offset / weight) / rate
                    if hi > lo:
                        cues.append((lo, hi, part))
                pause(0.14 if vertical else 0.20)
            pause(0.20 if vertical else 0.32)
    return cursor / rate, starts, cues


@lru_cache(maxsize=2)
def font_file(bold):
    family = 'Liberation Sans:style=Bold' if bold else 'Liberation Sans:style=Regular'
    return subprocess.check_output(['fc-match', '-f', '%{file}', family], text=True)


@lru_cache(maxsize=64)
def font(size, bold=False):
    return ImageFont.truetype(font_file(bold), size)


def wrap_pixels(draw, value, width, face):
    lines, line = [], ''
    for word in value.split():
        extended = f'{line} {word}' if line else word
        if line and draw.textlength(extended, font=face) > width:
            lines.append(line)
            line = word
        else:
            line = extended
    return lines + [line]


def fit_text(draw, x, y, width, value, size, fill=INK, bold=False, leading=1.16):
    face = font(size, bold)
    for line in wrap_pixels(draw, value, width, face):
        draw.text((x, y), line, font=face, fill=fill)
        y += math.ceil(size * leading)
    return y


def fit_art(canvas, art, rect):
    x0, y0, x1, y1 = rect
    factor = min((x1 - x0) / art.width, (y1 - y0) / art.height)
    resized = art.resize((round(art.width * factor), round(art.height * factor)), Image.Resampling.LANCZOS)
    canvas.paste(resized, (x0 + (x1 - x0 - resized.width) // 2, y0 + (y1 - y0 - resized.height) // 2))


@lru_cache(maxsize=len(FIGURES))
def poster(key):
    source = PHYSICS / 'figures' / f'{FIGURES[key]}.svg'
    png = subprocess.check_output(['magick', '-background', BG, str(source), 'png:-'])
    with Image.open(io.BytesIO(png)) as img:
        return img.convert('RGB')


def graphic_card(draw, rect, key, revealed, vertical):
    x0, y0, x1, y1 = rect
    title, steps, foot = CARDS[key]
    pad = 36 if vertical else 22
    width = x1 - x0 - 2 * pad
    draw.rounded_rectangle(rect, radius=22, fill=PANEL)
    top = fit_text(draw, x0 + pad, y0 + pad, width, title, 25 if vertical else 18, MINT, True) + pad // 2
    footer = y1 - (82 if vertical else 59)
    height = (footer - top) // len(steps)
    for i, step in enumerate(steps):
        start = top + height * i
        color = MINT if i < revealed else LINE
        draw.rounded_rectangle((x0 + pad, start, x0 + pad + 5, start + height - 9), radius=2, fill=color)
        fit_text(draw, x0 + pad + 17, start + 5, width - 17, step, 35 if vertical else 23, INK, True)
    fit_text(draw, x0 + pad, footer + 13, width, foot, 24 if vertical else 16, DIM)


def slide(scene, label, number, count, art, reveal, caption, size, full_chart=False):
    width, height = size
    vertical = height > width
    img = Image.new('RGB', size, BG)
    draw = ImageDraw.Draw(img)
    margin = 78 if vertical else 56
    right = width - (133 if vertical else margin)
    accent = GOLD if scene.key in ('contact', 'fuel', 'anchors') else MINT
    draw.rectangle((0, 0, width, 9 if vertical else 6), fill=accent)
    draw.text((margin, 63 if vertical else 34), 'MISTBORN PHYSICS LAB  /  PART 01',
              font=font(28 if vertical else 18, True), fill=accent)
    draw.text((margin, 114 if vertical else 65), f'{label}   ·   {number + 1:02d}/{count:02d}',
              font=font(24 if vertical else 17), fill=DIM)
    top = fit_text(draw, margin, 183 if vertical else 105, right - margin, scene.title,
                   68 if vertical else 52, INK, True)
    if vertical:
        art_box = (margin, max(top + 32, 414), right, max(top + 32, 414) + 502)
        bullet_y, bullet_w, bullet_size = art_box[3] + 35, right - margin - 29, 39
    elif full_chart:
        art_box = (margin + 55, top + 11, right - 55, height - 118)
        bullet_y, bullet_w, bullet_size = height - 105, right - margin - 30, 22
    else:
        art_box = (604, max(top + 28, 230), right, height - 113)
        bullet_y, bullet_w, bullet_size = max(top + 42, 244), 483, 29
    if art is not None:
        fit_art(img, art, art_box)
    else:
        graphic_card(draw, art_box, scene.key, reveal, vertical)
    for bullet in scene.bullets[:1] if full_chart else scene.bullets:
        draw.ellipse((margin, bullet_y + 12, margin + 10, bullet_y + 22), fill=accent)
        bullet_y = fit_text(draw, margin + 24, bullet_y, bullet_w, bullet, bullet_size, INK, leading=1.21)
        bullet_y += 25 if vertical else 17
    if vertical and caption:
        cap_y = max(bullet_y + 10, 1390)
        face = font(42, True)
        lines = wrap_pixels(draw, caption.replace('\n', ' '), right - margin - 46, face)
        draw.rounded_rectangle((margin - 4, cap_y, right, cap_y + 22 + 52 * len(lines)), radius=14, fill=PANEL)
        for i, line in enumerate(lines):
            draw.text((margin + 19, cap_y + 9 + 52 * i), line, font=face, fill=INK)
    y = 1728 if vertical else height - 57
    draw.line((margin, y - 12, right, y - 12), fill=LINE, width=2)
    draw.line((margin, y - 12, round(margin + (right - margin) * (number + 1) / count), y - 12), fill=accent, width=3)
    draw.text((margin, y + 3), 'UNOFFICIAL DEVLOG  /  SYNTHETIC NARRATION',
              font=font(21 if vertical else 14, True), fill=DIM)
    return img


def motion_assets(temp):
    assets = {}
    for key, (stem, start, duration) in MOTION.items():
        template = temp / f'{key}-motion-%03d.jpg'
        subprocess.run(['ffmpeg', '-hide_banner', '-loglevel', 'error', '-y', '-ss', start,
                        '-i', str(PHYSICS / 'video' / f'{stem}.webm'), '-t', duration,
                        '-vf', 'fps=5', '-q:v', '3', str(template)], check=True)
        assets[key] = sorted(temp.glob(f'{key}-motion-*.jpg'))
    return assets


def storyboard(temp, label, scenes, duration, starts, cues, size, thumbnail):
    vertical = size[1] > size[0]
    motion = motion_assets(temp)
    rendered = []
    used = set()
    cue_index = 0
    for i, (scene, start) in enumerate(zip(scenes, starts)):
        end = starts[i + 1] if i + 1 < len(starts) else duration
        sequence = motion.get(scene.key, []) if scene.key not in used else []
        used.add(scene.key)
        cuts = {start, end}
        cuts.update(start + j / 5 for j in range(1, len(sequence) + 1) if start + j / 5 < end)
        for t in (0.65, 1.30, 1.95):
            if start + t < end:
                cuts.add(start + t)
        if vertical:
            while cue_index < len(cues) and cues[cue_index][1] <= start:
                cue_index += 1
            relevant = []
            for a, b, text in cues[cue_index:]:
                if a >= end:
                    break
                relevant.append((a, b, text))
                cuts.update(t for t in (a, b) if start < t < end)
        if i == len(starts) - 1 and start < end - 0.20:
            cuts.add(end - 0.20)
        cuts = sorted(cuts)
        for a, b in zip(cuts, cuts[1:]):
            if b - a < 0.012:
                continue
            elapsed = a - start + 0.00001
            frame_index = int(elapsed * 5)
            art = poster(scene.key) if scene.key in FIGURES else None
            if frame_index < len(sequence):
                with Image.open(sequence[frame_index]) as src:
                    art = src.convert('RGB')
            caption = next((text for lo, hi, text in relevant if lo <= (a + b) / 2 < hi), '') if vertical else ''
            image = slide(scene, label, i, len(scenes), art, min(4, 1 + int(elapsed / 0.65)),
                          caption, size, full_chart=bool(sequence) and not vertical)
            if not rendered and thumbnail is not None:
                image.save(thumbnail, quality=92)
            frame = temp / f'frame-{len(rendered):04d}.jpg'
            image.save(frame, quality=90, subsampling=0)
            rendered.append((frame, a))
    playlist = temp / 'timeline.ffconcat'
    with playlist.open('w', encoding='utf-8') as handle:
        handle.write('ffconcat version 1.0\n')
        for i, (path, start) in enumerate(rendered):
            stop = rendered[i + 1][1] if i + 1 < len(rendered) else duration
            handle.write(f"file '{path}'\nduration {stop - start:.6f}\n")
        handle.write(f"file '{rendered[-1][0]}'\n")
    return playlist, len(rendered)


def timecode(seconds, *, captions=False):
    if captions:
        msec = round(seconds * 1000)
        seconds, ms = divmod(msec, 1000)
        minutes, s = divmod(seconds, 60)
        h, m = divmod(minutes, 60)
        return f'{h:02d}:{m:02d}:{s:02d},{ms:03d}'
    minutes, s = divmod(int(seconds), 60)
    h, m = divmod(minutes, 60)
    return f'{h}:{m:02d}:{s:02d}' if h else f'{m:02d}:{s:02d}'


def render(voice, edition, out):
    label, duration, files, minimum = EDITIONS[edition]
    scenes = [scene for stem in files for scene in scenes_from(stem)]
    words = sum(len(scene.speech.split()) for scene in scenes)
    if words < minimum:
        raise ValueError(f'{edition} has only {words} spoken words')
    vertical = edition == 'short'
    size = (1080, 1920) if vertical else (1280, 720)
    name = f'mistborn-part1-{edition}'
    with tempfile.TemporaryDirectory(prefix=f'mistborn-{edition}-') as folder:
        temp = Path(folder)
        speech = temp / 'speech.wav'
        natural, starts, cues = narrate(voice, scenes, speech, vertical)
        speed = natural / duration
        if not 0.72 <= speed <= 1.35:
            raise ValueError(f'{edition}: {natural:.1f} s narration needs an unnatural {speed:.2f}x tempo')
        starts = [0, *(t / speed for t in starts[1:])]
        cues = [(a / speed, b / speed, txt) for a, b, txt in cues]
        print(f'{edition}: {len(scenes)} scenes, {words} words; tempo {speed:.3f}x', flush=True)
        playlist, frames = storyboard(temp, label, scenes, duration, starts, cues, size,
                                      None if vertical else out / f'{name}-thumbnail.jpg')
        # Leave true-peak headroom for Opus and the platform's later transcode.
        audio_filter = (f'atempo={speed:.9f},highpass=f=65,loudnorm=I=-16:TP=-4.5:LRA=11,'
                        f'aresample=48000,volume=-1dB,apad=whole_dur={duration},atrim=duration={duration}')
        subprocess.run(['ffmpeg', '-hide_banner', '-loglevel', 'error', '-nostdin', '-y',
                        '-f', 'concat', '-safe', '0', '-i', str(playlist), '-i', str(speech),
                        '-map', '0:v', '-map', '1:a', '-fps_mode', 'vfr', '-pix_fmt', 'yuv420p',
                        '-c:v', 'libvpx-vp9', '-deadline', 'realtime', '-cpu-used', '5', '-row-mt', '1',
                        '-g', '20', '-threads', '2', '-crf', '27', '-b:v', '0', '-af', audio_filter,
                        '-c:a', 'libopus', '-b:a', '64k', '-t', str(duration),
                        '-metadata', f'title=Mistborn Physics Lab – Part 1 ({label})',
                        str(out / f'{name}.webm')], check=True)
    (out / f'{name}.srt').write_text(''.join(
        f'{i}\n{timecode(a, captions=True)} --> {timecode(b, captions=True)}\n{txt}\n\n'
        for i, (a, b, txt) in enumerate(cues, 1)), encoding='utf-8')
    if not vertical:
        (out / f'{name}-chapters.txt').write_text(''.join(
            f'{timecode(t)} {scene.title}\n' for t, scene in zip(starts, scenes)), encoding='utf-8')
    return {'edition': edition, 'target_s': duration, 'scenes': len(scenes), 'words': words,
            'timed_cues': len(cues), 'illustration_frames': frames, 'tempo_factor': speed}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--voice', required=True, type=Path, help='Piper voice .onnx with adjacent .onnx.json')
    parser.add_argument('--edition', choices=EDITIONS, action='append', help='repeat to select editions; default: all')
    parser.add_argument('--out', type=Path, default=OUTPUT)
    args = parser.parse_args()
    args.out.mkdir(parents=True, exist_ok=True)
    voice = PiperVoice.load(args.voice)
    for edition in args.edition or EDITIONS:
        print(json.dumps(render(voice, edition, args.out), ensure_ascii=False), flush=True)


if __name__ == '__main__':
    main()
