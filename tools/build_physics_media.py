#!/usr/bin/env python3
"""Render the physics guide from the saved depletion run and a coin-trace excerpt."""

import argparse
import csv
import io
import json
import subprocess
from functools import cache
from pathlib import Path
from xml.sax.saxutils import escape

from PIL import Image, ImageDraw, ImageFont
import typst

ROOT = Path(__file__).resolve().parents[1]
DOC = ROOT / "docs" / "physics"
WIDTH, HEIGHT, FPS = 960, 540, 24
BG, PANEL, GRID = "#101c2b", "#1b3042", "#385267"
INK, MUTED, BLUE, GOLD = "#edf5f9", "#abc3d1", "#62e2db", "#ffbf73"
WINDOW_MS = 1000 / 120
RATE_COLOR = {120: GOLD, 240: BLUE}
AIR_FIELDS = ("time_s", "height_m", "vertical_speed_m_s", "coin_height_m",
              "coin_vertical_speed_m_s", "coin_on_floor")


class Figure:
    def __init__(self, title, subtitle):
        self.items = [f'<svg xmlns="http://www.w3.org/2000/svg" width="{WIDTH}" height="{HEIGHT}" '
                      f'viewBox="0 0 {WIDTH} {HEIGHT}"><title>{escape(title)}</title>',
                      '<g font-family="Liberation Sans, sans-serif">']
        self.box(0, 0, WIDTH, HEIGHT, BG, 16)
        self.text(48, 63, title, 39, bold=True)
        self.text(50, 94, subtitle, 18, MUTED)

    def box(self, x, y, w, h, fill, radius=0):
        self.items.append(f'<rect x="{x}" y="{y}" width="{w}" height="{h}" rx="{radius}" fill="{fill}"/>')

    def text(self, x, y, value, size=17, fill=INK, align="start", bold=False):
        self.items.append(f'<text x="{x}" y="{y}" fill="{fill}" font-size="{size}" '
                          f'text-anchor="{align}" font-weight="{700 if bold else 400}">{escape(value)}</text>')

    def line(self, x1, y1, x2, y2, stroke=GRID, width=1, dash=""):
        self.items.append(f'<line x1="{x1}" y1="{y1}" x2="{x2}" y2="{y2}" stroke="{stroke}" '
                          f'stroke-width="{width}" stroke-dasharray="{dash}"/>')

    def curve(self, points, stroke, dash=""):
        coords = " ".join(f"{x:.2f},{y:.2f}" for x, y in points)
        self.items.append(f'<polyline points="{coords}" fill="none" stroke="{stroke}" '
                          f'stroke-width="2.8" stroke-dasharray="{dash}"/>')

    def dot(self, x, y, fill):
        self.items.append(f'<circle cx="{x}" cy="{y}" r="4.5" fill="{fill}" stroke="{BG}" stroke-width="1.5"/>')

    def save(self, name):
        path = DOC / "figures" / f"{name}.svg"
        path.write_text("\n".join([*self.items, "</g></svg>", ""]), encoding="utf-8")
        return path


def air_data(archive_dir):
    path = DOC / "data" / "air-samples.csv"
    if archive_dir is not None:
        with path.open("w", encoding="utf-8", newline="") as output:
            writer = csv.writer(output)
            writer.writerow(("case", "hz", *AIR_FIELDS))
            for case in ("default", "corner"):
                for hz in (120, 240):
                    source = (archive_dir / "block-caps.R2yUYZGl" / f"air-{hz}-8.csv" if case == "default"
                              else archive_dir / "play-corners.dBVtXX" / f"air-{hz}-800-2.csv")
                    with source.open(encoding="utf-8", newline="") as original:
                        for sample in csv.DictReader(original):
                            if float(sample["time_s"]) > 0.5:
                                break
                            writer.writerow((case, hz, *(sample[field] for field in AIR_FIELDS)))
    tracks = {(case, hz): [] for case in ("default", "corner") for hz in (120, 240)}
    with path.open(encoding="utf-8", newline="") as samples:
        for sample in csv.DictReader(samples):
            tracks[sample["case"], int(sample["hz"])].append(
                (1000 * float(sample["time_s"]), 1000 * float(sample["coin_height_m"]),
                 sample["coin_on_floor"] == "true"))
    return tracks


def depletion_figure():
    trace = ROOT / "artifacts" / "physics" / "sandbox_depletion_120_240.log"
    cases = {}
    for line in trace.read_text(encoding="utf-8").splitlines():
        if line.startswith("SANDBOX_DEPLETION "):
            report = json.loads(line.split(" ", 1)[1])
            if report["case"] == "five_ms":
                cases[report["hz"]] = report
    if set(cases) != {120, 240} or not all(report["pass"] for report in cases.values()):
        raise ValueError("Expected two passing five-millisecond records")
    f = Figure("The final 5 milliseconds", "100 N request / matching 8.333 ms simulation windows / Godot command trace")
    x0, x1 = 157, 907

    def x(ms):
        return x0 + (x1 - x0) * ms / WINDOW_MS

    for ms, label in ((0, "0"), (1000 / 240, "4.167"), (5.0, "5.000"), (WINDOW_MS, "8.333 ms")):
        f.line(x(ms), 150, x(ms), 415, GOLD if ms == 5 else GRID, 1.4, "4 4")
        f.text(x(ms), 136, label, 16, GOLD if ms == 5 else MUTED,
               "end" if ms == WINDOW_MS else "middle")
    for hz, y in ((120, 178), (240, 304)):
        f.text(49, y + 35, f"{hz} Hz", 24, RATE_COLOR[hz], bold=True)
        f.box(x0, y, x1 - x0, 56, PANEL, 8)
        for sample in cases[hz]["samples"]:
            start = x(1000 * sample["start_s"])
            stop = x(1000 * (sample["start_s"] + sample["authorized_burn_s"]))
            f.box(start + 2, y + 2, stop - start - 4, 52, RATE_COLOR[hz], 5)
            f.text((start + stop) / 2, y + 34, f'{sample["authored_target_x_ns"]:.3f}',
                   18, BG, "middle", True)
        f.text(x0, y + 85, f'{1000 * cases[hz]["authorized_burn_s"]:.3f} ms funded · '
               f'{cases[hz]["authored_target_x_ns"]:.3f} N·s commanded', 20)
    f.line(49, 431, 910, 431)
    f.text(50, 459, "Bar labels are N·s per update. Jolt still receives one command per physics tick.", 17, MUTED)
    return f.save("depletion"), x


def contact_figure(tracks):
    f = Figure("Launch agreement is not contact validation", "Original airborne coin traces / two different settings, each compared at matched times")
    panels = (("default", 90, 444, 0, 100, 700), ("corner", 552, 906, 200, 500, 50))
    top, bottom = 175, 399
    for case, x0, x1, t0, t1, max_mm in panels:
        x = lambda ms: x0 + (x1 - x0) * (ms - t0) / (t1 - t0)
        y = lambda mm: bottom - (bottom - top) * mm / max_mm
        f.text(x0 - 1, 131, "8 m/s link limit · 1,200 N" if case == "default" else "2 m/s link limit · 800 N",
               22, bold=True)
        f.text(x0, 155, "Coin center above floor, m" if case == "default" else "Coin center above floor, mm", 15, MUTED)
        f.box(x0, top, x1 - x0, bottom - top, PANEL)
        if case == "default":
            f.box(x0, top, x(50) - x0, bottom - top, "#184249")
        for value in (0, max_mm / 2, max_mm):
            f.line(x0, y(value), x1, y(value))
            f.text(x0 - 9, y(value) + 5, f"{value / 1000:g}" if case == "default" else f"{value:g}", 14, MUTED, "end")
        for ms in (t0, (t0 + t1) / 2, t1):
            f.text(x(ms), bottom + 23, f"{ms:g} ms" if ms == t1 else f"{ms:g}", 15, MUTED, "end" if ms == t1 else "middle")
        f.items.append(f'<clipPath id="{case}"><rect x="{x0}" y="{top}" width="{x1-x0}" height="{bottom-top}"/></clipPath><g clip-path="url(#{case})">')
        if case == "corner":
            f.line(x0, y(25), x1, y(25), MUTED, 1.5, "6 5")
        for hz, dash in ((240, ""), (120, "6 5")):
            samples = tracks[case, hz]
            f.curve(((x(ms), y(mm)) for ms, mm, _ in samples if t0 - 9 <= ms <= t1 + 9), RATE_COLOR[hz], dash)
            point = next(row for row in samples if row[2]) if case == "default" else min(samples, key=lambda row: row[1])
            f.dot(x(point[0]), y(point[1]), RATE_COLOR[hz])
        f.items.append("</g>")
        f.text(x0, 449, "dots: first Jolt floor reports" if case == "default" else "gray dash: 25 mm rest · dots: sampled minima", 16, MUTED)
    f.line(51, 472, 81, 472, GOLD, 2.8, "6 5")
    f.text(92, 478, "120 Hz", 16)
    f.line(190, 472, 220, 472, BLUE, 2.8)
    f.text(231, 478, "240 Hz", 16)
    f.text(337, 478, "Segments connect samples; they do not locate impact time.", 16, MUTED)
    return f.save("contact-traces"), panels


@cache
def caption_font():
    file = subprocess.check_output(["fc-match", "-f", "%{file}", "Liberation Sans:style=Bold"], text=True)
    return ImageFont.truetype(file, 21)


def movie(svg, name, duration, overlay):
    png = subprocess.check_output(["magick", "-background", BG, str(svg), "png:-"])
    with Image.open(io.BytesIO(png)) as image:
        base = image.convert("RGB")
    if base.size != (WIDTH, HEIGHT):
        raise ValueError(f"Unexpected raster size for {svg.name}: {base.size}")
    output = DOC / "video" / f"{name}.webm"
    command = ["ffmpeg", "-hide_banner", "-loglevel", "error", "-y", "-f", "rawvideo",
               "-pix_fmt", "rgb24", "-s", f"{WIDTH}x{HEIGHT}", "-r", str(FPS), "-i", "-",
               "-an", "-c:v", "libvpx-vp9", "-crf", "30", "-b:v", "0", "-deadline", "realtime",
               "-cpu-used", "5", "-threads", "2", "-pix_fmt", "yuv420p", str(output)]
    with subprocess.Popen(command, stdin=subprocess.PIPE) as encoder:
        for frame in range(duration * FPS):
            raster = base.copy()
            draw = ImageDraw.Draw(raster)
            caption = overlay(draw, frame / FPS)
            draw.rectangle((39, 487, 921, 528), fill=PANEL)
            draw.text((52, 496), caption, font=caption_font(), fill=INK)
            encoder.stdin.write(raster.tobytes())
        encoder.stdin.close()
        if encoder.wait():
            raise RuntimeError(f"FFmpeg failed for {output.name}")


def cursor(draw, x, y0, y1):
    draw.line((x, y0, x, y1), fill=INK, width=2)
    draw.polygon(((x - 5, y0), (x + 5, y0), (x, y0 + 8)), fill=INK)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--archive-dir", type=Path, help="refresh the short CSV excerpt from the preserved source runs")
    args = parser.parse_args()
    for subdir in ("data", "figures", "video"):
        (DOC / subdir).mkdir(exist_ok=True)
    depletion, x = depletion_figure()
    contact, panels = contact_figure(air_data(args.archive_dir))

    def depletion_overlay(draw, t):
        ms = WINDOW_MS * min(1, max(0, (t - 0.8) / 5.0))
        cursor(draw, x(ms), 149, 414)
        if ms < 1000 / 240:
            return "Both rates start with 0.040 reserve units."
        if ms < 5:
            return "240 Hz: one full update, then only the remaining 0.833 ms."
        return "Both rates fund 5 ms: 0.500 N·s commanded, not a delivered-impulse measurement."

    def contact_overlay(draw, t):
        early = t < 5
        _, x0, x1, *_ = panels[0 if early else 1]
        progress = min(1, t / 4.6 if early else (t - 5) / 4)
        cursor(draw, x0 + (x1 - x0) * progress, 175, 399)
        if early:
            return "Compare the free launch in the shaded 0–50 ms window."
        return "The low-speed run remains a failure. First contact reports are not impact times."

    movie(depletion, "fuel-depletion", 9, depletion_overlay)
    movie(contact, "free-launch-and-contact", 11, contact_overlay)
    for stem in ("mechanics", "validation"):
        typst.compile(str(DOC / f"{stem}.typ"), output=str(DOC / f"{stem}.pdf"), root=str(DOC))


if __name__ == "__main__":
    main()
