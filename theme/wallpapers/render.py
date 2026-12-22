#!/usr/bin/env python3
"""
TwilightOS theme backgrounds: five landscapes, each at dawn, day, sunset and night.

    python theme/wallpapers/render.py                       all 20, 2560x1440
    python theme/wallpapers/render.py --width 960 ocean-sunset forest-dawn     quick drafts

Everything is computed here from noise and geometry (needs numpy and Pillow): there are no
photographs or outside images in these pictures.

    mountains  ray-cast terrain with snow, haze and a lake that mirrors it
    dunes      ray-cast sand with wind ripples and long shadows
    ocean      waves with a sky reflection and a path of sunlight, islands on the horizon
    forest     ridges of individually grown firs with mist between them
    city       a skyline in five layers above a river

SPDX-FileCopyrightText: 2026 TwilightOS Project
SPDX-License-Identifier: GPL-2.0-or-later
"""
import argparse
import os
from concurrent.futures import ProcessPoolExecutor

import numpy as np
from PIL import Image, ImageDraw

HERE = os.path.dirname(os.path.abspath(__file__))
F = np.float32


# ---------------------------------------------------------------- small tools
def rgb(h):
    h = h.lstrip("#")
    c = np.array([int(h[i:i + 2], 16) for i in (0, 2, 4)], F) / 255
    return c ** 2.2                                  # colours are mixed in linear light


def lerp(a, b, t):
    return a + (b - a) * t


def smooth(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def blur(a, r):
    """Close to a Gaussian blur: three box blurs of radius r in each direction."""
    r = max(1, int(round(r)))
    a = a.astype(np.float64)
    for axis in (0, 1):
        for _ in range(3):
            pad = [(0, 0), (0, 0)]
            pad[axis] = (r + 1, r)
            s = np.cumsum(np.pad(a, pad, mode="edge"), axis=axis)
            n = a.shape[axis]
            a = (np.take(s, np.arange(2 * r + 1, 2 * r + 1 + n), axis) - np.take(s, np.arange(0, n), axis)) / (2 * r + 1)
    return a.astype(F)


_perm = np.random.default_rng(20261223).permutation(256).astype(np.int32)
_perm = np.concatenate([_perm, _perm])
_ang = np.arange(256) * (2 * np.pi / 256)
_gx, _gy = np.cos(_ang).astype(F), np.sin(_ang).astype(F)


def noise(x, y):
    """Gradient noise, about -1..1."""
    xi, yi = np.floor(x), np.floor(y)
    xf, yf = (x - xi).astype(F), (y - yi).astype(F)
    xi, yi = xi.astype(np.int32) & 255, yi.astype(np.int32) & 255
    u, v = xf * xf * xf * (xf * (xf * 6 - 15) + 10), yf * yf * yf * (yf * (yf * 6 - 15) + 10)
    a, b = _perm[xi] + yi, _perm[(xi + 1) & 255] + yi

    def g(h, dx, dy):
        k = _perm[h & 511]
        return _gx[k] * dx + _gy[k] * dy
    n0 = lerp(g(a, xf, yf), g(b, xf - 1, yf), u)
    n1 = lerp(g(a + 1, xf, yf - 1), g(b + 1, xf - 1, yf - 1), u)
    return lerp(n0, n1, v) * 1.5


def fbm(x, y, octaves=6, gain=0.5, lac=2.03):
    s, a, t = 0, 1.0, 0
    for i in range(octaves):
        s = s + a * noise(x + 17.3 * i, y - 9.1 * i)
        t += a
        a *= gain
        x, y = x * lac, y * lac
    return s / t


def ridged(x, y, octaves=8, gain=0.5, lac=2.07):
    s, a, w, t = 0, 1.0, 1.0, 0
    for i in range(octaves):
        n = 1 - np.abs(noise(x + 31.7 * i, y + 11.9 * i))
        n = n * n * w
        s = s + a * n
        t += a
        w = np.clip(n * 1.6, 0, 1)
        a *= gain
        x, y = x * lac, y * lac
    return s / t


# ---------------------------------------------------------------- light at each time of day
class Light:
    def __init__(self, zenith, mid, low, haze, sun, ambient, cloud_lit, cloud_dark, direction, disc, night=0.0, expose=1.0):
        self.zenith, self.mid, self.low, self.haze = map(rgb, (zenith, mid, low, haze))
        self.sun, self.ambient = rgb(sun[0]) * sun[1], rgb(ambient[0]) * ambient[1]
        self.cloud_lit, self.cloud_dark = rgb(cloud_lit), rgb(cloud_dark)
        d = np.array(direction, F)
        self.dir = d / np.linalg.norm(d)             # towards the light: right, up, away from us
        self.disc = disc                             # where the sun or moon stands: share of width, height
        self.night, self.expose = night, expose


LIGHT = {
    "dawn": Light("#35549a", "#a58fb8", "#ffc9a0", "#d9a9ae", ("#ffb48a", 2.3), ("#7f8fc4", 0.62), "#ffd9bf", "#8e7ba6", (-0.80, 0.30, -0.35), (0.33, 0.40)),
    "day": Light("#1c5fae", "#5f9fd8", "#cfe5f2", "#a9c9e2", ("#fff0d8", 2.5), ("#86aede", 0.70), "#ffffff", "#9db4cc", (0.55, 0.72, -0.40), (0.72, 0.16)),
    "sunset": Light("#2a3570", "#b06a90", "#ffae6e", "#c4808c", ("#ff8a4a", 2.6), ("#6a5a9c", 0.60), "#ffb27c", "#6b4778", (0.82, 0.22, -0.30), (0.70, 0.42)),
    "night": Light("#040818", "#0c1738", "#24345f", "#1b294f", ("#a9c0ff", 0.50), ("#33477f", 0.42), "#46598c", "#0f1a38", (0.40, 0.65, -0.35), (0.66, 0.20), night=1.0),
}


class Scene:
    """A picture being painted, in linear light, with the horizon at a share of its height."""

    def __init__(self, w, h, light, horizon, seed):
        self.w, self.h, self.L = w, h, light
        self.hy = horizon * h
        self.seed = seed
        self.rng = np.random.default_rng(seed)
        self.y, self.x = np.mgrid[0:h, 0:w].astype(F)
        self.k = h / 1440                            # sizes are given for 1440 lines

    # -------------------------------------------------------- sky
    def sky(self, clouds=0.5, disc=True, disc_at=None, height=None):
        L, w, h = self.L, self.w, self.h
        t = np.clip(self.y / (height or self.hy), 0, 1)[..., None]
        c = np.where(t < 0.58, lerp(L.zenith, L.mid, smooth(0, 0.58, t)), lerp(L.mid, L.low, smooth(0.58, 1.0, t)))
        sx, sy = (disc_at or L.disc)
        sx, sy = sx * w, sy * h
        r = np.hypot(self.x - sx, (self.y - sy)) / h
        warm = L.sun / max(L.sun.max(), 1e-3)
        c = c + warm * ((0.34 * np.exp(-r * 5.5) + 0.42 * np.exp(-r * 17))[..., None]) * (0.30 if L.night else 1.0)
        if L.night:
            c = self._stars(c)
        if disc:
            R = 0.0205 * h * (1.15 if L.night else 1.0)
            d = np.hypot(self.x - sx, self.y - sy)
            m = np.clip(R - d + 0.5, 0, 1)[..., None]
            if L.night:
                u, v = (self.x - sx) / R, (self.y - sy) / R
                maria = smooth(0.0, 0.5, fbm(u * 1.3 + 4, v * 1.3 + 9, 4))
                limb = np.sqrt(np.clip(1 - u * u - v * v, 0, 1)) * 0.35 + 0.65
                face = (rgb("#f6f3e6") * (limb * (1 - 0.42 * maria))[..., None])
                c = lerp(c, face, m)
            else:
                c = lerp(c, warm * 1.5 + 0.35, m)
        self.sun_r = r
        return self._clouds(c, clouds) if clouds > 0 else c

    def _stars(self, c):
        rng = np.random.default_rng(99)
        layer = np.zeros((self.h, self.w), F)
        # a faint band of the Milky Way
        band = (self.x / self.w - 0.15) * 0.9 - (1 - self.y / self.h) * 0.75
        band = np.exp(-(band / 0.13) ** 2)
        dust = fbm(self.x / self.h * 5, self.y / self.h * 5, 6)
        c = c + rgb("#8fa3d8") * (band * np.clip(0.55 + dust * 1.1, 0, 1) * 0.085)[..., None]
        n = 2600
        xs, ys, m = rng.random(n) * self.w, rng.random(n) ** 1.2 * self.hy, rng.random(n) ** 7
        extra = rng.random(n) < 0.35
        ys = np.where(extra, np.clip((1 - ((xs / self.w - 0.15) * 0.9 + rng.normal(0, 0.09, n)) / 0.75) * self.h, 0, self.hy), ys)
        for x, y, b in zip(xs, ys, m):
            r = (0.55 + 1.25 * b) * self.k
            x0, x1, y0, y1 = int(max(0, x - 4 * r)), int(min(self.w, x + 4 * r + 2)), int(max(0, y - 4 * r)), int(min(self.h, y + 4 * r + 2))
            if x1 <= x0 or y1 <= y0:
                continue
            d2 = (self.x[y0:y1, x0:x1] - x) ** 2 + (self.y[y0:y1, x0:x1] - y) ** 2
            layer[y0:y1, x0:x1] += (0.13 + 0.95 * b) * np.exp(-d2 / (2 * (r * 0.72) ** 2))
        fade = 1 - smooth(0.55, 1.0, self.y / self.hy)
        return c + (layer * fade)[..., None] * rgb("#e9edff")

    def _clouds(self, c, amount):
        """A cloud deck seen in perspective, lit from the side the light is on."""
        L = self.L
        above = np.clip((self.hy - self.y) / self.h, 0.012, 1)
        depth = 0.42 / (above + 0.06)
        u, v = (self.x / self.w - 0.5) * depth * 2.6 + self.seed * 1.7, depth * 2.2 + self.seed
        warp = fbm(u * 0.6, v * 0.6, 3)

        def density(du, dv):
            return fbm(u * 0.85 + warp * 0.9 + du, v * 1.5 + warp * 0.5 + dv, 7, 0.54)
        d = density(0, 0)
        cover = smooth(0.30 - amount * 0.42, 0.72 - amount * 0.30, d)
        toward = density(0.10 * np.sign(L.dir[0] or 1), -0.10)
        lit = np.clip(0.55 + (d - toward) * 2.6, 0, 1)
        near_sun = np.exp(-self.sun_r * 3.2)
        col = lerp(L.cloud_dark, L.cloud_lit, lit[..., None]) * (1 + 0.55 * near_sun * (0.2 if L.night else 1))[..., None]
        fade = smooth(0.0, 0.10, above) * (1 - 0.35 * smooth(0.3, 0.6, above))
        return lerp(c, col, (cover * fade * 0.86)[..., None])

    # -------------------------------------------------------- terrain by ray casting
    def cast(self, height, eye, focal, near, far, steps):
        """First hit of every pixel's ray with height(x, z). Returns distance (inf = sky) and x, z."""
        zs = np.geomspace(near, far, steps).astype(F)
        cols = (np.arange(self.w, dtype=F) - self.w / 2) / (focal * self.w)
        X, Z = cols[None, :] * zs[:, None], np.repeat(zs[:, None], self.w, 1)
        top = np.maximum.accumulate((height(X, Z) - eye) / Z, axis=0)         # slope of the skyline so far
        slope = (self.hy - np.arange(self.h, dtype=F)) / (focal * self.w)      # slope of each row's ray
        dist = np.full((self.h, self.w), np.inf, F)
        for i in range(self.w):
            k = np.searchsorted(top[:, i], slope)
            hit = k < steps
            kk = np.clip(k, 1, steps - 1)
            a, b = top[kk - 1, i], top[kk, i]
            t = np.clip((slope - a) / np.maximum(b - a, 1e-9), 0, 1)
            z = zs[kk - 1] * (zs[kk] / zs[kk - 1]) ** t
            dist[hit, i] = np.where(k[hit] == 0, zs[0], z[hit])
        return dist, cols[None, :] * dist

    def normal(self, height, X, Z, e, where=None):
        if where is not None:                        # only the pixels that show ground
            H, n = np.zeros_like(X), np.zeros(X.shape + (3,), F)
            n[..., 1] = 1
            H[where], n[where] = self.normal(height, X[where], Z[where], e)
            return H, n
        h0 = height(X, Z)
        gx, gz = (height(X + e, Z) - h0) / e, (height(X, Z + e) - h0) / e
        n = np.stack([-gx, np.ones_like(gx), -gz], -1)
        return h0, n / np.linalg.norm(n, axis=-1, keepdims=True)

    def shadow(self, height, X, Z, H, reach, n=14, where=None):
        """Soft cast shadows: walk from the ground towards the light."""
        if where is not None:
            out = np.ones_like(X)
            out[where] = self.shadow(height, X[where], Z[where], H[where], reach, n)
            return out
        d = self.L.dir
        s = np.ones_like(X)
        for i in range(1, n + 1):
            t = reach * (i / n) ** 1.7
            s = np.minimum(s, 1 - np.clip((height(X + d[0] * t, Z + d[2] * t) - (H + d[1] * t)) / (0.03 * reach * (0.25 + i / n)), 0, 1))
        return s

    def save(self, c, path, out):
        L = self.L
        c = np.clip(c * L.expose, 0, None)
        c = c * (1 + c * 0.10) / (1 + c * 0.32)                              # gentle shoulder for bright parts
        # bloom
        lum = np.clip(c.max(-1) - 0.62, 0, 1)
        if lum.max() > 0:
            c = c + (blur(lum, 14 * self.k) * 0.5 + blur(lum, 46 * self.k) * 0.4)[..., None] * (L.sun / max(L.sun.max(), 1e-3)) * 0.55
        c = np.clip(c, 0, 1) ** (1 / 2.2)
        # a little grain keeps wide gradients from banding
        c = c + np.random.default_rng(5).normal(0, 0.0045, c.shape[:2])[..., None]
        im = Image.fromarray((np.clip(c, 0, 1) * 255 + 0.5).astype(np.uint8))
        if im.size != out:
            im = im.resize(out, Image.LANCZOS)
        im.save(path, quality=90, optimize=True, progressive=True)


# ---------------------------------------------------------------- the five places
def mirror(s, c, row, strength, waves):
    """Colour of the picture above the horizon, mirrored in water with ripples."""
    r = np.clip(2 * row - s.y + waves * strength, 0, row - 1)
    x = np.clip(s.x + waves * strength * 0.35, 0, s.w - 1)
    y0, x0 = r.astype(np.int32), x.astype(np.int32)
    return c[y0, x0]


def mountains(s):
    L = s.L
    sky = s.sky(clouds=0.42, disc=bool(L.night), disc_at=(0.70, 0.12) if L.night else (1.02 if L.dir[0] > 0 else -0.02, 0.50))

    def height(X, Z, o=9):
        wx = X + 0.35 * noise(X * 0.55 + 3, Z * 0.55)
        r = ridged(wx * 0.24 + 5.2, Z * 0.24 + 1.4, o, 0.43)
        rise = smooth(3.4, 11.5, Z + 0.5 * np.abs(X) - 0.35 * noise(X * 0.8, Z * 0.8))
        valley = 0.55 + 0.45 * smooth(0.0, 2.6, np.abs(X + 0.7 - 0.10 * Z))
        low = 0.055 * fbm(X * 2.2, Z * 2.2, 5) + 0.10 * smooth(2.2, 3.8, Z + 0.85 * np.abs(X - 0.15)) - 0.085
        return low + rise * valley * (r ** 1.75) * 2.75
    eye = 0.16
    dist, X = s.cast(height, eye, 0.92, 0.7, 26, 1100)
    land = np.isfinite(dist)
    Z = np.where(land, dist, 26).astype(F)
    X = np.where(land, X, 0).astype(F)
    H, n = s.normal(height, X, Z, 0.006, land)
    water = land & (H < 0)
    detail = fbm(X * 14, Z * 14, 5)
    slope = n[..., 1]
    rock = lerp(rgb("#4b4a55"), rgb("#8a8088"), np.clip(0.5 + detail * 0.8, 0, 1)[..., None])
    meadow = lerp(rgb("#26391f"), rgb("#5d6b36"), np.clip(0.5 + fbm(X * 6, Z * 6, 4), 0, 1)[..., None])
    woods = lerp(rgb("#0f1f1a"), rgb("#24402c"), np.clip(0.5 + fbm(X * 40, Z * 40, 3) * 1.2, 0, 1)[..., None])
    ground = lerp(meadow, woods, smooth(-0.05, 0.22, fbm(X * 2.6 + 8, Z * 2.6, 4) + 0.10)[..., None])
    ground = lerp(ground, rock, np.maximum(smooth(0.80, 0.58, slope), smooth(0.42, 0.85, H + detail * 0.22))[..., None])
    # snow lies by the broad shape of the slope, not on every pebble
    _, broad = s.normal(lambda a, b: height(a, b, 5), X, Z, 0.03, land & ~water)
    snow = smooth(0.50, 0.92, H + detail * 0.20 + 0.10 * fbm(X * 3, Z * 3, 3)) * smooth(0.34, 0.56, broad[..., 1] * 0.75 + slope * 0.25 + detail * 0.07)
    base = lerp(ground, rgb("#eef2fb"), snow[..., None])
    sh = s.shadow(lambda a, b: height(a, b, 6), X, Z, H + 0.01, 3.2, where=land & ~water & ((n * L.dir).sum(-1) > 0))
    sun = np.clip(((n * 0.65 + broad * 0.35) * L.dir).sum(-1), 0, 1) * sh
    # cracks and layers in the rock, wind-packed ridges in the snow
    bare = smooth(0.35, 0.75, H) * (1 - snow)
    gully = ridged(X * 9 + Z * 4 + detail * 0.5, H * 3.2 + Z * 2, 6, 0.55) - 0.45
    layer = noise(X * 1.5 + gully, H * 30 + detail * 2.0)
    base = base * np.clip(1 + bare * (gully * 1.1 + layer * 0.13) + snow * gully * 0.12, 0.3, 1.5)[..., None]
    sun = sun * np.clip(1 + bare * gully * 0.9 + snow * gully * 0.22, 0.25, 1.6)
    c = base * (L.sun * sun[..., None] + L.ambient * (0.45 + 0.55 * slope)[..., None])
    air = 1 - np.exp(-np.clip(Z - 2.0, 0, None) / 17)
    mist = np.exp(-np.clip(H, 0, None) * 6.5) * smooth(3.5, 9, Z) * (0.35 + 0.65 * np.clip(0.5 + fbm(X * 0.7, Z * 0.5 + 6, 4), 0, 1))
    c = lerp(c, L.haze, np.clip(air + mist * 0.62, 0, 0.94)[..., None])
    pic = np.where(land[..., None], c, sky)
    # the lake
    row = s.hy + 3 * s.k
    waves = fbm(X * 26, Z * 60, 4) * smooth(0, 1, (s.y - s.hy) / (0.25 * s.h))
    calm = mirror(s, pic, row, 95 * s.k, waves)
    fres = 0.86 - 0.42 * smooth(0, 0.42, (s.y - s.hy) / s.h)
    lake = calm * fres[..., None] + rgb("#0c2233") * (L.ambient.max() * 0.65)
    lake = lake + L.haze * (0.05 * smooth(0.45, 0.7, fbm(X * 3, Z * 18, 3) + 0.4))[..., None]
    pic = np.where(water[..., None], lake, pic)
    return firs_in_front(s, pic, [(-0.02, 0.17, 26, 0.36), (0.86, 1.02, 22, 0.32)])


def dunes(s):
    L = s.L
    sky = s.sky(clouds=0.20, disc_at=(L.disc[0], 0.26 if L.night or L.dir[1] > 0.6 else 0.415))
    s_ = 0.16

    def ridge(u, p):            # long windward side, crest, short slip face
        f = u - np.floor(u)
        return np.where(f < p, smooth(0, 1, f / p) ** 1.05, smooth(0, 1, (1 - f) / (1 - p)) ** 1.35)

    def height(X, Z):
        a = X * 0.23 + 0.13 * Z + 0.62 * noise(X * 0.13 + 2, Z * 0.09) + 0.07 * noise(X * 0.5, Z * 0.4)
        b = X * 0.10 - 0.115 * Z + 0.75 * noise(X * 0.075 + 9, Z * 0.06 + 4)
        big = ridge(b, 0.68) * (0.70 + 0.45 * noise(X * 0.09, Z * 0.09 + 7))
        return 1.02 * big + 0.42 * ridge(a, 0.72) * (0.65 + 0.5 * noise(X * 0.16 + 5, Z * 0.14)) - 0.10
    eye = 1.42
    dist, X = s.cast(height, eye, 0.85, 1.0, 90, 1300)
    land = np.isfinite(dist)
    Z = np.where(land, dist, 90).astype(F)
    X = np.where(land, X, 0).astype(F)
    H, n = s.normal(height, X, Z, 0.012, land)
    # wind ripples, finer the closer they are
    ph = (X * 0.9 + Z * 0.55 + 0.35 * fbm(X * 1.3, Z * 1.3, 3)) * 120
    near = np.exp(-Z / 4.2)
    rip = (np.cos(ph) + 0.35 * np.cos(ph * 2 + 1)) * near * 0.12 * np.clip(0.6 + fbm(X * 0.8, Z * 0.8 + 3, 3), 0, 1)
    n = n + np.stack([rip * 0.9, np.zeros_like(rip), rip * 0.55], -1)
    n /= np.linalg.norm(n, axis=-1, keepdims=True)
    grain = fbm(X * 30, Z * 30, 3) * near
    base = lerp(rgb("#c98a55"), rgb("#e8b67c"), np.clip(0.5 + fbm(X * 1.1, Z * 1.1, 4) + grain * 0.5, 0, 1)[..., None])
    sh = s.shadow(height, X, Z, H + 0.008, 7.0, 22, where=land & ((n * L.dir).sum(-1) > 0))
    sun = np.clip((n * L.dir).sum(-1), 0, 1) * sh
    if L.night:                                      # moonlight takes the colour out of sand
        base = lerp(base, rgb("#8c93b4"), 0.72)
    strength = 0.62 if L.dir[1] > 0.6 else 1.12      # a high sun lights every slope at once
    c = base * (L.sun * (sun * strength)[..., None] + L.ambient * (0.62 + 0.3 * n[..., 1])[..., None] * (0.75 if strength < 1 else 1))
    air = 1 - np.exp(-np.clip(Z - 5, 0, None) / 48)
    c = lerp(c, L.haze, np.clip(air, 0, 0.92)[..., None])
    return np.where(land[..., None], c, sky)


def ocean(s):
    L = s.L
    at = (0.66, 0.26 if L.night or L.dir[1] > 0.6 else 0.452)
    sky = s.sky(clouds=0.55, disc_at=at)
    # islands
    pic = sky
    for x0, wd, tall, z, sd in ((0.10, 0.20, 0.150, 0.62, 3), (0.30, 0.13, 0.066, 0.76, 8), (0.93, 0.13, 0.095, 0.70, 5), (0.50, 0.09, 0.022, 0.90, 6)):
        u = (s.x / s.w - x0) / wd
        env = np.clip(1 - u * u, 0, 1) ** 1.35
        top = tall * env * (0.72 + 0.55 * ridged(s.x / s.w * 9 + sd, np.full_like(s.x, sd * 1.7), 7))
        up = (s.hy - s.y) / s.h
        m = np.clip((top - up) * s.h / 1.4, 0, 1) * (up > -0.001)
        side = fbm(s.x / s.w * 42 + sd, s.y / s.h * 30, 6)
        g = noise(s.x / s.w * 26 + sd + side * 0.7, s.y / s.h * 10) * np.sign(L.dir[0])
        body = lerp(rgb("#22332c"), rgb("#6d6a62"), np.clip(0.42 + side * 0.9, 0, 1)[..., None])
        col = body * (L.sun * np.clip(0.26 + g * 0.65, 0.02, 1)[..., None] * 0.62 + L.ambient * 0.8)
        fog = np.clip(z * 0.80 + 0.25 * np.exp(-np.clip(up, 0, 1) * 60), 0, 0.96)
        pic = lerp(pic, lerp(col, L.haze, fog[..., None]), m[..., None])
    # the sea: real distances, so waves get finer towards the horizon
    below = np.clip((s.y - s.hy) / s.h, 0.0004, 1)
    Z = 0.16 / below
    X = (s.x / s.w - 0.5) * Z * 1.9
    far = np.exp(-Z / 26)
    e = 0.012 + Z * 0.0022

    def swell(a, b):
        w = fbm(a * 0.35 + 3, b * 0.35, 2)
        return (0.42 * noise(a * 0.9 + w, b * 2.3) + 0.27 * (1 - 2 * np.abs(noise(a * 2.1 + w * 2 + 7, b * 5.2)))
                + 0.15 * (1 - 2 * np.abs(noise(a * 5.3 + 1, b * 12.0))) + 0.075 * noise(a * 13, b * 27) + 0.035 * noise(a * 31, b * 60))
    h0 = swell(X, Z)
    sx, sz = (swell(X + e, Z) - h0) / e, (swell(X, Z + e) - h0) / e
    amp = 0.060 * (0.25 + 0.75 * far)
    nx, nz = -sx * amp, -sz * amp
    # mirrored sky, bent by the waves
    ry = np.clip(s.hy - (s.y - s.hy) * 0.80 - np.abs(nz) * 0.42 * s.h - 2, 0, s.hy - 1)
    rx = np.clip(s.x + nx * 0.42 * s.w, 0, s.w - 1)
    refl = pic[ry.astype(np.int32), rx.astype(np.int32)]
    view = below / np.sqrt(below ** 2 + 0.30)
    fres = 0.10 + 0.86 * (1 - np.clip(view + nz * 0.9, 0, 1)) ** 3.2
    deep = rgb({"dawn": "#1d4a63", "day": "#0c5c86", "sunset": "#2b2f58", "night": "#050d22"}[s.time])
    lift = np.clip(0.5 + h0 * 1.25, 0, 1)
    sea = lerp(deep * (0.55 + 0.75 * lift)[..., None], refl, np.clip(fres, 0, 1)[..., None])
    # sunlight on the water
    spread = 0.018 + 0.16 * below ** 0.75
    lane = np.exp(-(((s.x / s.w - at[0]) + nx * 0.55) / spread) ** 2)
    spark = smooth(0.52, 0.98, 0.5 + nz * 2.4 + noise(X * 17, Z * 52) * 0.36 + 0.20 * (1 - smooth(0, 0.12, below)))
    warm = L.sun / max(L.sun.max(), 1e-3)
    sea = sea + warm * (lane * (0.10 + 1.15 * spark) * (0.55 if L.night else 0.95))[..., None]
    foam = smooth(0.70, 0.95, lift + 0.12 * noise(X * 22, Z * 40)) * smooth(0.16, 0.6, below) * 0.30
    sea = lerp(sea, (L.cloud_lit * 0.8), foam[..., None])
    sea = lerp(sea, L.haze, (np.exp(-below * 46) * 0.62)[..., None])
    return np.where((s.y >= s.hy)[..., None], sea, pic)


def fir(draw, rng, x, y, t, col, lean=0.0):
    """One fir, base at x,y and t tall: drooping, uneven branches on a thin trunk."""
    draw.polygon([(x - t * 0.012, y), (x + t * 0.012, y), (x + t * 0.003 + lean, y - t), (x - t * 0.003 + lean, y - t)], fill=col)
    n = int(np.clip(t / 5.5, 9, 60))
    full = rng.uniform(0.15, 0.215)
    for i in range(n):
        f = (i + rng.uniform(-0.3, 0.3)) / n
        if f < 0.01:
            continue
        cy = y - t * (1 - f * 0.93)
        cx = x + lean * (1 - f)
        for side in (-1, 1):
            r = t * full * (f ** 0.85) * rng.uniform(0.62, 1.08)
            drop, th = r * rng.uniform(0.22, 0.46), t * 0.93 / n * rng.uniform(1.0, 1.7)
            draw.polygon([(cx, cy - th * 0.75), (cx + side * r * 0.55, cy + drop * 0.36), (cx + side * r, cy + drop),
                          (cx + side * r * 0.62, cy + drop * 0.72 + th * 0.35), (cx + side * r * 0.30, cy + drop * 0.55 + th * 0.55), (cx, cy + th * 0.55)], fill=col)


def firs_in_front(s, pic, groups):
    """Dark firs framing the edges of a view."""
    L = s.L
    im = Image.new("L", (s.w, s.h), 0)
    d = ImageDraw.Draw(im)
    rng = np.random.default_rng(12)
    for a, b, n, tall in groups:
        outer = a if a < 0.5 else b
        for _ in range(n):
            x = rng.uniform(a, b)
            edge = 1 - min(1, abs(x - outer) / (b - a))
            t = s.h * tall * (0.35 + 0.75 * edge) * rng.uniform(0.7, 1.05)
            fir(d, rng, x * s.w, s.h * (1.005 + 0.04 * rng.random()), t, 255)
    m = np.asarray(im, F) / 255
    tone = rgb("#0a1712") * (L.ambient * 1.5) + rgb("#1b3326") * L.sun * 0.05
    return lerp(pic, tone, m[..., None])


def forest(s):
    L = s.L
    at = (L.disc[0] + (0.06 if s.time == "dawn" else 0), {"dawn": 0.335, "day": 0.25, "sunset": 0.345, "night": 0.25}[s.time])
    pic = s.sky(clouds=0.38, disc_at=at, height=0.62 * s.h)
    rng = s.rng
    warm = L.sun / max(L.sun.max(), 1e-3)
    glow = np.exp(-np.hypot(s.x / s.w - at[0], (s.y / s.h - at[1]) * 0.9) * 3.4)
    xs = np.arange(s.w, dtype=F) / s.w
    layers = 9
    for i in range(layers):
        f = i / (layers - 1)
        near = f ** 1.55
        base = 0.40 + 0.56 * f ** 1.12
        line = base - (0.105 * (1 - f) + 0.045) * fbm(xs * (2.1 + 0.9 * f) + i * 5.7, np.full_like(xs, i * 3.1), 4) * 1.6
        if i < 3:
            line = line - 0.06 * ridged(xs * 1.7 + i * 2.3, np.full_like(xs, i + 0.5), 6) + 0.03
        t = s.h * lerp(0.017, 0.40, near)
        im = Image.new("L", (s.w, s.h), 0)
        d = ImageDraw.Draw(im)
        d.polygon([(0, s.h)] + [(k, line[min(k, s.w - 1)] * s.h) for k in range(0, s.w + 3, 3)] + [(s.w, s.h)], fill=255)
        step = t * lerp(0.17, 0.135, f)
        x = -t * 0.2
        clump = 0.0
        while x < s.w + t * 0.2:
            k = int(np.clip(x, 0, s.w - 1))
            clump = 0.5 + 0.5 * float(noise(np.array([x / t * 0.23 + i * 9]), np.array([i * 1.3]))[0])
            if f < 0.85 or clump > 0.42:
                fir(d, rng, x, line[k] * s.h + t * lerp(0.05, 0.16, f) * (0.6 + rng.random()), t * (0.38 + 0.62 * clump) * rng.uniform(0.62, 1.22), 255, lean=rng.normal(0, 0.006) * t)
            x += step * rng.uniform(0.55, 1.5)
        m = np.asarray(im, F) / 255
        # colour: cooler and paler with distance; tops catch the light
        depth = (s.y / s.h - line[None, :]) / max(t / s.h, 1e-3)
        tex = fbm(s.x / t * 5 + i, s.y / t * 5, 4)
        body = lerp(rgb("#2c5a55"), rgb("#12302c"), f)
        col = body * (L.ambient * 1.5 + L.sun * (0.20 * (1 - smooth(-0.9, 0.2, depth)) * (0.6 + 0.8 * tex))[..., None])
        air = lerp(0.88, 0.0, f ** 0.60)
        cool = lerp(L.haze, L.mid * 0.9, 0.55 * smooth(0.2, 0.9, f))
        fogcol = cool * (1 + 0.55 * glow)[..., None] + warm * (0.16 * glow * (0.3 if L.night else 1))[..., None]
        col = lerp(col, fogcol, air)
        # mist gathers at the foot of every ridge
        bank = smooth(-0.15, 1.15, depth) * (0.55 + 0.75 * fbm(s.x / s.w * 3.2 + i * 4, s.y / s.h * 5 + i, 5)) * lerp(0.95, 0.10, f)
        col = lerp(col, fogcol, np.clip(bank, 0, 0.96)[..., None])
        pic = lerp(pic, col, m[..., None])
    return pic


def city(s):
    L = s.L
    at = (0.70, {"dawn": 0.40, "day": 0.25, "sunset": 0.43, "night": 0.25}[s.time])
    pic = s.sky(clouds=0.46, disc_at=at)
    rng = s.rng
    H, W, k = s.h, s.w, s.k
    lamps = {"dawn": 0.32, "day": 0.0, "sunset": 0.62, "night": 1.0}[s.time]
    base = s.hy + 0.012 * H
    if L.night or lamps > 0.5:           # light the city throws into the haze
        pic = pic + rgb("#ff9a5c") * (0.13 * lamps * np.exp(-np.clip(base - s.y, 0, None) / (0.13 * H)))[..., None]
    warm = L.sun / max(L.sun.max(), 1e-3)
    layers = 5
    for i in range(layers):
        f = i / (layers - 1)
        canvas = np.zeros((H, W, 3), F)
        mask = np.zeros((H, W), F)
        glow = np.zeros((H, W, 3), F)
        unit = lerp(38, 92, f) * k
        x = -unit * rng.random()
        while x < W:
            w = unit * rng.uniform(0.62, 1.45)
            c = (x + w / 2) / W
            centre = 0.55 * np.exp(-((c - 0.36) / 0.13) ** 2) + 0.48 * np.exp(-((c - 0.74) / 0.15) ** 2)
            tall = H * (lerp(0.105, 0.045, f) + lerp(0.36, 0.17, f) * centre * rng.uniform(0.25, 1.0) ** 0.8 * (1.45 if rng.random() < 0.10 and f < 0.8 else 1.0) + 0.05 * rng.random())
            x0, x1, y0, y1 = int(max(0, x)), int(min(W, x + w)), int(base - tall), int(base)
            style = rng.random()
            if x1 - x0 > 2:
                face = lerp(rgb("#5b6a86"), rgb("#2b3447"), rng.random()) * rng.uniform(0.75, 1.2)
                if style > 0.72:
                    face = lerp(rgb("#7b6257"), rgb("#4a3a3c"), rng.random())
                # stepped crowns and spires
                parts = [(x0, x1, y0)]
                if style < 0.34 and w > 26 * k:
                    a = int(w * 0.18)
                    parts += [(x0 + a, x1 - a, y0 - int(w * 0.30)), (x0 + 2 * a, x1 - 2 * a, y0 - int(w * 0.52))]
                elif style > 0.86:
                    a = int(w * 0.30)
                    parts += [(x0 + a, x1 - a, y0 - int(w * 0.18))]
                lit_side = 1 if L.dir[0] > 0 else -1
                for px0, px1, py0 in parts:
                    if px1 - px0 < 2 or py0 >= y1:
                        continue
                    ww = px1 - px0
                    g = np.linspace(0, 1, ww, dtype=F) if lit_side > 0 else np.linspace(1, 0, ww, dtype=F)
                    split = (g > 0.62).astype(F)                     # two visible faces
                    v = np.linspace(1.0, 0.45, y1 - py0, dtype=F)[:, None]
                    sh = L.ambient * 1.05 + 0
                    canvas[py0:y1, px0:px1] = face * (sh * (0.75 + 0.2 * g)[None, :, None] + L.sun * (0.10 + 0.50 * split)[None, :, None] * v[..., None] * 0.62)
                    mask[py0:y1, px0:px1] = 1
                    # windows
                    cw, ch = lerp(5.2, 9.5, f) * k * rng.uniform(0.9, 1.25), lerp(6.4, 11.5, f) * k * rng.uniform(0.9, 1.2)
                    nx, ny = int(ww / cw), int((y1 - py0) / ch)
                    if nx < 2 or ny < 2:
                        continue
                    on = rng.random((ny, nx)) < (0.05 + 0.42 * rng.random() ** 1.8) * lamps * lerp(1.0, 0.75, f)
                    if rng.random() < 0.25:
                        on |= (rng.random((ny, 1)) < 0.16 * lamps)            # whole floors at work
                    tint = np.where(rng.random((ny, nx, 1)) < 0.74, rgb("#ffc777"), rgb("#cfe2ff")) * rng.uniform(0.35, 1.25, (ny, nx, 1))
                    yy, xx = np.arange(y1 - py0), np.arange(ww)
                    iy, ix = np.minimum((yy / ch).astype(int), ny - 1), np.minimum((xx / cw).astype(int), nx - 1)
                    fy, fx = yy / ch - iy, xx / cw - ix
                    pane = ((fy > 0.28) & (fy < 0.80))[:, None] & ((fx > 0.20) & (fx < 0.80))[None, :]
                    lit = on[iy][:, ix] & pane
                    dark = pane & ~lit
                    region = canvas[py0:y1, px0:px1]
                    glass = L.low * 0.30 + L.mid * 0.22
                    region[dark] = region[dark] * 0.62 + glass * 0.30
                    t = tint[iy][:, ix]
                    region[lit] = t[lit] * 0.92
                    glow[py0:y1, px0:px1][lit] += t[lit] * 0.55
                if style < 0.10 or style > 0.95:
                    mx, my = (x0 + x1) // 2, parts[-1][2]
                    q = max(1, int(1.6 * k))
                    top = int(my - w * 0.75)
                    canvas[top:my, mx:mx + q] = rgb("#3a4256") * L.ambient
                    mask[top:my, mx:mx + q] = 1
                    if lamps > 0.3:
                        glow[max(0, top - q):top + q, mx - q:mx + 2 * q] += rgb("#ff4a3a") * 2.4
                        canvas[top:top + q, mx:mx + q] = rgb("#ff5a48")
            x += w * rng.uniform(0.86, 1.12)
        air = lerp(0.80, 0.06, f ** 0.8)
        low = np.exp(-np.clip(base - s.y, 0, None) / (0.09 * H)) * 0.30 * (1 - f * 0.7)
        fog = L.haze + (rgb("#ff9a5c") * 0.10 * lamps if lamps > 0.5 else 0)
        canvas = lerp(canvas, fog, np.clip(air + low, 0, 0.95)[..., None])
        pic = np.where(mask[..., None] > 0, canvas, pic)
        if lamps > 0:
            for ch in range(3):
                pic[..., ch] += blur(np.minimum(glow[..., ch], 3), 7 * k) * (0.75 * (1 - air))
    # embankment with lamps
    q = int(base)
    wall = slice(q, int(np.ceil(q + 0.012 * H)))          # down to the first row of water
    pic[wall] = rgb("#2a3042") * (L.ambient * 1.1 + L.sun * 0.08)
    if lamps > 0:
        dots = np.zeros((H, W), F)
        for x in np.arange(18 * k, W, 58 * k):
            dots[q - int(7 * k):q - int(3 * k), int(x):int(x + 4 * k)] = 1
        g = dots * 1.6 + blur(dots, 8 * k) * 9
        pic += rgb("#ffc27a") * (g * lamps * 0.8)[..., None]
    # the river: reflections stretched and broken by ripples
    row = q + 0.012 * H
    below = np.clip((s.y - row) / H, 0.0005, 1)
    Z = 0.12 / below
    X = (s.x / W - 0.5) * Z * 2
    rip = fbm(X * 3.0, Z * 9.0, 5, 0.6)
    src = np.zeros_like(pic)
    n = 9
    for j in range(n):                                # smear downwards, as moving water does
        r = np.clip(row - (s.y - row) * lerp(0.62, 1.38, j / (n - 1)) - rip * 34 * k, 0, row - 1).astype(np.int32)
        xx = np.clip(s.x + rip * (30 + 240 * below) * k * 0.5, 0, W - 1).astype(np.int32)
        src += pic[r, xx]
    src /= n
    water = src * (0.80 - 0.42 * smooth(0, 0.42, below) + 0.22 * rip)[..., None] + rgb("#0b1c30") * (L.ambient * 0.9)
    lane = np.exp(-((s.x / W - at[0] + rip * 0.03) / (0.02 + 0.10 * below)) ** 2) * smooth(0.12, 0.55, rip + 0.2)
    water = water + warm * (lane * (0.10 if L.night else 0.34))[..., None]
    pic = np.where((s.y >= row)[..., None], water, pic)
    return pic


SCENES = {"mountains": (mountains, 0.60, 3), "dunes": (dunes, 0.50, 11), "ocean": (ocean, 0.50, 5), "forest": (forest, 0.62, 7), "city": (city, 0.63, 21)}


def make(job):
    name, width, out = job
    scene, time = name.split("-")
    paint, horizon, seed = SCENES[scene]
    big = width if width < 1600 else width * 5 // 4       # finals are drawn larger and scaled down
    s = Scene(big, big * 9 // 16, LIGHT[time], horizon, seed)
    s.time = time
    os.makedirs(out, exist_ok=True)
    s.save(paint(s), os.path.join(out, name + ".jpg"), (width, width * 9 // 16))
    return name


if __name__ == "__main__":
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("names", nargs="*", help="scene-time, a scene, or nothing for all")
    ap.add_argument("--width", type=int, default=2560)
    ap.add_argument("--out", default=os.path.join(HERE, "scenes"))
    ap.add_argument("--jobs", type=int, default=4)
    a = ap.parse_args()
    every = [f"{s}-{t}" for s in SCENES for t in LIGHT]
    want = [n for n in every if not a.names or n in a.names or n.split("-")[0] in a.names]
    with ProcessPoolExecutor(a.jobs) as ex:
        for n in ex.map(make, [(n, a.width, a.out) for n in want]):
            print(n, flush=True)
