"""Generates custom MNEMo AI app icons for Windows (.ico) and Android (mipmap PNGs)
using only Python's standard library (zero external dependencies).
"""

import math
import os
import struct
import zlib


def _lerp(a: float, b: float, t: float) -> float:
    return a + (b - a) * t


def _lerp_color(c1: tuple[int, int, int], c2: tuple[int, int, int], t: float) -> tuple[int, int, int]:
    t = max(0.0, min(1.0, t))
    return (
        int(_lerp(c1[0], c2[0], t)),
        int(_lerp(c1[1], c2[1], t)),
        int(_lerp(c1[2], c2[2], t)),
    )


def _brand_color(u: float) -> tuple[int, int, int]:
    # Purple -> Electric Blue -> Turquoise gradient matching the MNEMo logo
    stops = [
        (0.0, (180, 124, 255)),
        (0.38, (79, 139, 255)),
        (0.75, (46, 232, 214)),
        (1.0, (157, 123, 255)),
    ]
    for i in range(len(stops) - 1):
        t0, c0 = stops[i]
        t1, c1 = stops[i + 1]
        if u <= t1:
            return _lerp_color(c0, c1, (u - t0) / max(1e-6, t1 - t0))
    return stops[-1][1]


def _dist_to_segment(px: float, py: float, ax: float, ay: float, bx: float, by: float) -> float:
    vx, vy = bx - ax, by - ay
    wx, wy = px - ax, py - ay
    len_sq = vx * vx + vy * vy
    t = 0.0 if len_sq == 0 else max(0.0, min(1.0, (wx * vx + wy * vy) / len_sq))
    dx, dy = px - (ax + t * vx), py - (ay + t * vy)
    return math.hypot(dx, dy)


def _render_rgba(size: int) -> bytes:
    buf = bytearray(size * size * 4)
    half = size / 2.0
    corner_r = size * 0.22
    inner_half = half - corner_r

    # Stylized bold 'M' strokes in normalized [0..1] coordinates
    segments = [
        (0.26, 0.72, 0.26, 0.28),
        (0.26, 0.28, 0.50, 0.58),
        (0.50, 0.58, 0.74, 0.28),
        (0.74, 0.28, 0.74, 0.72),
    ]
    stroke_r = 0.072

    for y in range(size):
        ny = (y + 0.5) / size
        for x in range(size):
            nx = (x + 0.5) / size
            idx = (y * size + x) * 4

            # Rounded square SDF
            qx = max(abs(x + 0.5 - half) - inner_half, 0.0)
            qy = max(abs(y + 0.5 - half) - inner_half, 0.0)
            sdf = math.hypot(qx, qy) - corner_r
            if sdf > 1.0:
                continue  # transparent outside rounded icon

            alpha = int(max(0.0, min(1.0, 1.0 - sdf)) * 255)

            # Deep obsidian-navy to royal-purple background gradient
            bg_t = (nx * 0.55 + ny * 0.45)
            r, g, b = _lerp_color((5, 9, 24), (42, 16, 88), bg_t)

            # Subtle glowing ring
            ring_dist = abs(math.hypot(nx - 0.5, ny - 0.5) - 0.39)
            if ring_dist < 0.025:
                glow = (1.0 - ring_dist / 0.025) * 0.45
                rc, gc, bc = _brand_color(nx)
                r = int(_lerp(r, rc, glow))
                g = int(_lerp(g, gc, glow))
                b = int(_lerp(b, bc, glow))

            # Crisp gradient 'M' emblem
            min_d = min(_dist_to_segment(nx, ny, *seg) for seg in segments)
            edge = 1.6 / size
            if min_d < stroke_r + edge:
                cov = max(0.0, min(1.0, (stroke_r + edge - min_d) / edge))
                mc, mgc, mbc = _brand_color(nx)
                r = int(_lerp(r, mc, cov))
                g = int(_lerp(g, mgc, cov))
                b = int(_lerp(b, mbc, cov))

            buf[idx] = r
            buf[idx + 1] = g
            buf[idx + 2] = b
            buf[idx + 3] = alpha

    return bytes(buf)


def _encode_png(size: int, rgba: bytes) -> bytes:
    raw_rows = bytearray()
    stride = size * 4
    for y in range(size):
        raw_rows.append(0)  # filter type 0
        raw_rows.extend(rgba[y * stride : (y + 1) * stride])

    def chunk(tag: bytes, data: bytes) -> bytes:
        crc = zlib.crc32(tag + data) & 0xFFFFFFFF
        return struct.pack(">I", len(data)) + tag + data + struct.pack(">I", crc)

    ihdr = struct.pack(">IIBBBBB", size, size, 8, 6, 0, 0, 0)
    idat = zlib.compress(bytes(raw_rows), level=9)
    return b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", ihdr) + chunk(b"IDAT", idat) + chunk(b"IEND", b"")


def write_windows_ico(path: str) -> None:
    sizes = [256, 64, 48, 32, 16]
    pngs = [_encode_png(s, _render_rgba(s)) for s in sizes]
    os.makedirs(os.path.dirname(path), exist_ok=True)

    header = struct.pack("<HHH", 0, 1, len(sizes))
    offset = 6 + 16 * len(sizes)
    entries = bytearray()
    for s, png in zip(sizes, pngs):
        w_byte = 0 if s >= 256 else s
        entries.extend(struct.pack("<BBBBHHII", w_byte, w_byte, 0, 0, 1, 32, len(png), offset))
        offset += len(png)

    with open(path, "wb") as f:
        f.write(header)
        f.write(entries)
        for png in pngs:
            f.write(png)


def write_android_mipmaps(res_dir: str) -> None:
    densities = {
        "mipmap-mdpi": 48,
        "mipmap-hdpi": 72,
        "mipmap-xhdpi": 96,
        "mipmap-xxhdpi": 144,
        "mipmap-xxxhdpi": 192,
    }
    for folder, size in densities.items():
        out_path = os.path.join(res_dir, folder, "ic_launcher.png")
        os.makedirs(os.path.dirname(out_path), exist_ok=True)
        with open(out_path, "wb") as f:
            f.write(_encode_png(size, _render_rgba(size)))


def write_web_icons(web_dir: str) -> None:
    targets = {
        "favicon.png": 32,
        os.path.join("icons", "Icon-192.png"): 192,
        os.path.join("icons", "Icon-512.png"): 512,
        os.path.join("icons", "Icon-maskable-192.png"): 192,
        os.path.join("icons", "Icon-maskable-512.png"): 512,
    }
    for rel_path, size in targets.items():
        out_path = os.path.join(web_dir, rel_path)
        os.makedirs(os.path.dirname(out_path), exist_ok=True)
        with open(out_path, "wb") as f:
            f.write(_encode_png(size, _render_rgba(size)))


if __name__ == "__main__":
    if os.path.isdir("windows"):
        write_windows_ico(os.path.join("windows", "runner", "resources", "app_icon.ico"))
        print("Generated windows/runner/resources/app_icon.ico")
    if os.path.isdir("android"):
        write_android_mipmaps(os.path.join("android", "app", "src", "main", "res"))
        print("Generated Android ic_launcher.png mipmaps")
    if os.path.isdir("web"):
        write_web_icons("web")
        print("Generated Web icons and favicon.png")
