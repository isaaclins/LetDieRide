#!/usr/bin/env python3
"""Generate original runtime art/audio assets for release builds.

The outputs are deterministic and created from code in this repository, so
they can be redistributed with the game without third-party asset ambiguity.
"""

import math
import struct
import wave
import zlib
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]


def clamp(value, lo=0, hi=255):
    return max(lo, min(hi, int(round(value))))


def write_png(path, width, height, pixel_fn):
    raw = bytearray()
    for y in range(height):
        raw.append(0)
        for x in range(width):
            raw.extend(pixel_fn(x, y))

    def chunk(kind, data):
        body = kind + data
        return struct.pack(">I", len(data)) + body + struct.pack(">I", zlib.crc32(body) & 0xFFFFFFFF)

    png = b"\x89PNG\r\n\x1a\n"
    png += chunk(b"IHDR", struct.pack(">IIBBBBB", width, height, 8, 6, 0, 0, 0))
    png += chunk(b"IDAT", zlib.compress(bytes(raw), 9))
    png += chunk(b"IEND", b"")
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_bytes(png)


def mix_color(a, b, t):
    return tuple(a[i] * (1 - t) + b[i] * t for i in range(4))


def rounded_rect_alpha(x, y, w, h, radius):
    px = abs(x - w / 2 + 0.5) - (w / 2 - radius)
    py = abs(y - h / 2 + 0.5) - (h / 2 - radius)
    ox = max(px, 0)
    oy = max(py, 0)
    dist = math.sqrt(ox * ox + oy * oy) + min(max(px, py), 0) - radius
    return clamp(255 - dist * 42)


def coin_pixel_factory(tone, frame, size=16):
    palettes = {
        "silver": ((102, 124, 132, 255), (218, 235, 229, 255), (70, 83, 88, 255)),
        "gold": ((139, 91, 28, 255), (253, 208, 84, 255), (91, 54, 18, 255)),
        "bronce": ((126, 72, 38, 255), (226, 139, 72, 255), (79, 43, 26, 255)),
    }
    shadow, highlight, rim = palettes[tone]
    squash = [1.0, 0.86, 0.68, 0.52, 0.68, 0.86][(frame - 1) % 6]
    cx = (size - 1) / 2
    cy = (size - 1) / 2

    def pixel(x, y):
        nx = (x - cx) / (6.2 * squash)
        ny = (y - cy) / 6.4
        d = nx * nx + ny * ny
        if d > 1:
            return (0, 0, 0, 0)
        shine = max(0, 1 - math.sqrt(d))
        light = max(0, 1 - math.sqrt((x - 5.2) ** 2 + (y - 4.6) ** 2) / 8)
        edge = 1 if d > 0.72 else 0
        base = mix_color(shadow, highlight, 0.25 + 0.55 * shine + 0.35 * light)
        if edge:
            base = mix_color(base, rim, 0.45)
        if abs(x - cx) < 0.8 * squash and 4 <= y <= 11:
            base = mix_color(base, highlight, 0.22)
        return tuple(clamp(c) for c in base[:3]) + (255,)

    return pixel


def generate_coins():
    for tone in ("silver", "gold", "bronce"):
        for frame in range(1, 7):
            write_png(
                ROOT / "content" / "icon" / "currency" / tone / f"{frame}.png",
                16,
                16,
                coin_pixel_factory(tone, frame),
            )


def icon_pixel(x, y):
    w = h = 1024
    alpha = rounded_rect_alpha(x, y, w, h, 116)
    if alpha <= 0:
        return (0, 0, 0, 0)

    gx = x / (w - 1)
    gy = y / (h - 1)
    felt_a = (14, 44, 37, 255)
    felt_b = (20, 82, 65, 255)
    gold = (238, 181, 64, 255)
    cream = (242, 236, 216, 255)
    ink = mix_color(felt_a, felt_b, 0.35 + 0.35 * gx + 0.25 * gy)

    stripe = (x + y * 0.55) % 92
    if stripe < 4:
        ink = mix_color(ink, (80, 122, 92, 255), 0.16)

    # Gold table arc.
    dx = x - 338
    dy = y - 426
    arc = abs(math.sqrt(dx * dx + dy * dy) - 298)
    if arc < 22 and x < 690 and y > 210:
        ink = mix_color(ink, gold, (22 - arc) / 22 * 0.9)

    dice = [
        (322, 322, -0.24, 1),
        (524, 490, 0.17, 5),
        (690, 330, 0.28, 2),
    ]
    for cx, cy, rot, pips in dice:
        cos_r = math.cos(rot)
        sin_r = math.sin(rot)
        lx = (x - cx) * cos_r + (y - cy) * sin_r
        ly = -(x - cx) * sin_r + (y - cy) * cos_r
        if abs(lx) < 110 and abs(ly) < 110:
            local_alpha = rounded_rect_alpha(lx + 110, ly + 110, 220, 220, 26) / 255
            if local_alpha > 0:
                ink = mix_color(ink, cream, local_alpha * 0.94)
                if abs(abs(lx) - 108) < 5 or abs(abs(ly) - 108) < 5:
                    ink = mix_color(ink, gold, 0.34)
                pip_positions = {
                    1: [(0, 0)],
                    2: [(-46, -46), (46, 46)],
                    5: [(-48, -48), (48, -48), (0, 0), (-48, 48), (48, 48)],
                }[pips]
                for px, py in pip_positions:
                    if (lx - px) ** 2 + (ly - py) ** 2 < 17 ** 2:
                        ink = mix_color(ink, (25, 38, 36, 255), 0.96)

    # Monogram slash.
    slash_dist = abs((x - 310) * 0.72 - (y - 690))
    if 210 < x < 760 and 540 < y < 850 and slash_dist < 28:
        ink = mix_color(ink, gold, 0.88)

    return tuple(clamp(c) for c in ink[:3]) + (alpha,)


def generate_icon():
    write_png(ROOT / "content" / "icon" / "icon.png", 1024, 1024, icon_pixel)


def write_wav(path, duration, sample_rate, sample_fn):
    path.parent.mkdir(parents=True, exist_ok=True)
    total = int(duration * sample_rate)
    with wave.open(str(path), "wb") as wav:
        wav.setnchannels(1)
        wav.setsampwidth(2)
        wav.setframerate(sample_rate)
        frames = bytearray()
        for i in range(total):
            t = i / sample_rate
            value = max(-1, min(1, sample_fn(t)))
            frames.extend(struct.pack("<h", int(value * 32767)))
        wav.writeframes(bytes(frames))


def generate_audio():
    sr = 44100

    def music(t):
        beat = 0.5
        chord_roots = [146.83, 174.61, 196.00, 164.81]
        root = chord_roots[int(t / 4) % len(chord_roots)]
        step = int((t % 4) / beat)
        arp = [1, 1.5, 2, 2.5, 2, 1.5, 1.25, 1.5][step]
        env = 0.42 + 0.58 * math.exp(-((t % beat) / beat) * 4.5)
        bass = math.sin(2 * math.pi * root * 0.5 * t) * 0.24
        pulse = math.sin(2 * math.pi * root * arp * t)
        shimmer = math.sin(2 * math.pi * root * arp * 2.01 * t) * 0.35
        hat = (math.sin(2 * math.pi * 7.5 * t) > 0.92) * 0.035 * math.sin(2 * math.pi * 2600 * t)
        return (bass + (pulse + shimmer) * 0.12 * env + hat) * 0.55

    def hit(t):
        env = math.exp(-t * 30)
        body = math.sin(2 * math.pi * (180 - 90 * min(t, 0.12)) * t)
        click = math.sin(2 * math.pi * 1200 * t) * math.exp(-t * 90)
        return (body * 0.65 + click * 0.25) * env

    def glass(t):
        env = math.exp(-t * 8)
        tones = (
            math.sin(2 * math.pi * 940 * t) * 0.35
            + math.sin(2 * math.pi * 1320 * t) * 0.28
            + math.sin(2 * math.pi * 1710 * t) * 0.18
        )
        tick = math.sin(2 * math.pi * 4200 * t) * math.exp(-t * 45) * 0.24
        return (tones + tick) * env * 0.5

    write_wav(ROOT / "content" / "sfx" / "music.wav", 24.0, sr, music)
    write_wav(ROOT / "content" / "sfx" / "hit.wav", 0.35, sr, hit)
    write_wav(ROOT / "content" / "sfx" / "glass-cracking.wav", 1.1, sr, glass)


def main():
    generate_coins()
    generate_icon()
    generate_audio()


if __name__ == "__main__":
    main()
