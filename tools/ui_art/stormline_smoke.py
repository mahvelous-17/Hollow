"""Stormline's smoke: a puff of road dust in 16 frames, lit from above with its own shadow.

    python stormline_smoke.py <out.png>

A cloud of noise is carved in 3D, light is sent down through it and the picture is taken through
what is left, so the puff has a bright top and a dark belly and reads as round.
"""
import sys

import numpy as np
from PIL import Image
from scipy.ndimage import gaussian_filter, zoom

N, CELL = 112, 256
rng = np.random.default_rng(5)
noise = sum(zoom(rng.normal(size=(k + 3,) * 3), (N + 24) / (k + 3), order=3)[:N + 24, :N + 24, :N + 24] / k ** .62 for k in (5, 10, 20, 40))
noise = (noise - noise.min()) / np.ptp(noise)
g = np.mgrid[0:N, 0:N, 0:N] / (N - 1) * 2 - 1                    # z (toward the eye), y (down), x
sheet = Image.new("RGBA", (CELL * 4, CELL * 4))
lobes = [(rng.normal(size=3) * .33, rng.uniform(.34, .58)) for _ in range(16)]
mean = sum(c for c, _ in lobes) / len(lobes)
lobes = [((c - mean) * .9, r) for c, r in lobes]
for i in range(16):
    t = i / 15
    grow = .62 + .42 * t ** .6
    body = np.max([1 - np.sqrt(((g - (c * grow * 1.15)[:, None, None, None]) ** 2).sum(0)) / (r * grow) for c, r in lobes], 0)
    s = int(t * 22)
    d = np.clip(body * 2.0 - (noise[s:s + N, 24 - s:24 - s + N, s // 2:s // 2 + N] - .26) * (2.3 + 1.7 * t), 0, 1)
    d *= np.clip((1 - np.sqrt((g ** 2).sum(0))) * 6, 0, 1) * (1 - t ** 1.8 * .97) * .2
    shade = np.exp(-1.15 * np.cumsum(d, axis=1)) * .80 + np.exp(-.5 * np.cumsum(d, axis=0)) * .12 + .08
    through = np.exp(-np.cumsum(d, axis=0))
    a = 1 - through[-1]
    light = (shade * through * d).sum(0) / np.maximum((through * d).sum(0), 1e-5)
    rgb = np.clip(gaussian_filter(light, .6) * 1.15, 0, 1)
    im = np.dstack([rgb, rgb, rgb, a])
    frame = Image.fromarray((im * 255).astype(np.uint8), "RGBA").resize((CELL, CELL), Image.LANCZOS)
    sheet.paste(frame, (i % 4 * CELL, i // 4 * CELL))
sheet.save(sys.argv[1])
