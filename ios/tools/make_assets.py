#!/usr/bin/env python3
"""Gera ícone e imagens de abertura em PNG, sem dependências."""

import struct
import zlib
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1] / "Resources"
BG = (255, 255, 255, 255)
PAPER = (255, 255, 255, 255)
INK = (0, 0, 0, 255)
FOLD = (220, 220, 220, 255)


def chunk(tag, data):
    return struct.pack(">I", len(data)) + tag + data + struct.pack(">I", zlib.crc32(tag + data) & 0xFFFFFFFF)


def write_png(path, width, height, paint):
    raw = bytearray()
    for y in range(height):
        raw.append(0)
        for x in range(width):
            raw.extend(paint(x, y, width, height))
    ihdr = struct.pack(">IIBBBBB", width, height, 8, 6, 0, 0, 0)
    png = b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", ihdr) + chunk(b"IDAT", zlib.compress(bytes(raw), 9)) + chunk(b"IEND", b"")
    path.write_bytes(png)


def in_m(nx, ny):
    if not (0.08 <= ny <= 0.92 and 0.08 <= nx <= 0.92):
        return False
    if 0.10 <= nx <= 0.24 or 0.76 <= nx <= 0.90:
        return True
    left = abs((nx - 0.18) / 0.32 - (ny - 0.12) / 0.50)
    right = abs((0.82 - nx) / 0.32 - (ny - 0.12) / 0.50)
    if ny <= 0.64 and (left < 0.16 or right < 0.16):
        return True
    return False


def paint_icon(x, y, width, height):
    nx = x / max(width - 1, 1)
    ny = y / max(height - 1, 1)
    margin = 0.14
    if not (margin <= nx <= 1 - margin and margin <= ny <= 1 - margin):
        return BG
    page_x = (nx - margin) / (1 - 2 * margin)
    page_y = (ny - margin) / (1 - 2 * margin)
    if page_x > 0.72 and page_y < 0.28 and (page_x - 0.72) + (0.28 - page_y) < 0.28:
        return FOLD
    glyph_x = (page_x - 0.12) / 0.76
    glyph_y = (page_y - 0.16) / 0.70
    if 0 <= glyph_x <= 1 and 0 <= glyph_y <= 1 and in_m(glyph_x, glyph_y):
        return INK
    return PAPER


def write_launch(path, width, height):
    side = min(width, height)
    box = max(int(side * 0.28), 1)
    left = (width - box) // 2
    top = (height - box) // 2
    emblem = []
    for y in range(box):
        row = bytearray()
        for x in range(box):
            row.extend(paint_icon(x, y, box, box))
        emblem.append(bytes(row))
    pixel = bytes(BG)
    raw = bytearray()
    right = width - left - box
    for y in range(height):
        raw.append(0)
        if top <= y < top + box:
            raw.extend(pixel * left)
            raw.extend(emblem[y - top])
            raw.extend(pixel * right)
        else:
            raw.extend(pixel * width)
    ihdr = struct.pack(">IIBBBBB", width, height, 8, 6, 0, 0, 0)
    png = b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", ihdr) + chunk(b"IDAT", zlib.compress(bytes(raw), 9)) + chunk(b"IEND", b"")
    path.write_bytes(png)


def main():
    ROOT.mkdir(parents=True, exist_ok=True)
    icons = {
        "AppIcon29x29.png": 29,
        "AppIcon29x29@2x.png": 58,
        "AppIcon40x40.png": 40,
        "AppIcon40x40@2x.png": 80,
        "AppIcon60x60.png": 60,
        "AppIcon60x60@2x.png": 120,
        "AppIcon76x76.png": 76,
        "AppIcon76x76@2x.png": 152,
    }
    for name, size in icons.items():
        write_png(ROOT / name, size, size, paint_icon)
        print(name, size)

    launches = {
        "Launch-iPad-Portrait.png": (768, 1024),
        "Launch-iPad-Portrait@2x.png": (1536, 2048),
        "Launch-iPad-Landscape.png": (1024, 768),
        "Launch-iPad-Landscape@2x.png": (2048, 1536),
        "Launch-iPhone.png": (320, 480),
        "Launch-iPhone@2x.png": (640, 960),
        "Launch-iPhone-568h@2x.png": (640, 1136),
    }
    for name, (width, height) in launches.items():
        write_launch(ROOT / name, width, height)
        print(name, width, height)


if __name__ == "__main__":
    main()
