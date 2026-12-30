# Myriad's mist: ink let go in still water, simulated. It rolls up on itself, thins and is gone.
#
#   python tools/ui_art/myriad_mist.py <out dir>      ->  Mist.png, 8 x 8 frames of 128, white (tinted in the game)
import os, sys
import numpy as np
from PIL import Image
from scipy.ndimage import gaussian_filter, map_coordinates

OUT = sys.argv[1]; os.makedirs(OUT, exist_ok=True)
N = 256; rng = np.random.default_rng(9); Y, X = np.mgrid[0:N, 0:N].astype(np.float32); C = N / 2
noise = lambda s: (lambda n: n / n.std())(gaussian_filter(rng.standard_normal((N, N)), s, mode="wrap"))
r = np.hypot(X - C, Y - C); ang = np.arctan2(Y - C, X - C)
ink = np.clip(1.25 - r / (40 * (1 + .16 * np.sin(3 * ang + 1) + .12 * np.sin(5 * ang))), 0, 1) ** .5 * (1 + .25 * noise(4))
p = noise(13) * 26 + noise(6) * 7; v, u = np.gradient(p); u, v = v.astype(np.float32), -u.astype(np.float32)
kx, ky = np.fft.rfftfreq(N) * 2 * np.pi, np.fft.fftfreq(N)[:, None] * 2 * np.pi; k2 = kx ** 2 + ky ** 2; k2[0, 0] = 1
sheet = np.zeros((1024, 1024, 4), np.uint8); f = 0
for i in range(128):
    push = 2.6 * np.exp(-i / 13) * np.clip(r / 40, 0, 1)                      # flung outward at first
    back = [Y - v - push * (Y - C) / (r + 1), X - u - push * (X - C) / (r + 1)]
    ink = map_coordinates(ink, back, order=1); u, v = (map_coordinates(q, back, order=1, mode="grid-wrap") for q in (u, v))
    w = (np.roll(v, -1, 1) - np.roll(v, 1, 1) - np.roll(u, -1, 0) + np.roll(u, 1, 0)) / 2; a = np.abs(w)
    gx, gy = (np.roll(a, -1, 1) - np.roll(a, 1, 1)) / 2, (np.roll(a, -1, 0) - np.roll(a, 1, 0)) / 2; m = np.hypot(gx, gy) + 1e-4
    u += .22 * gy / m * w; v -= .22 * gx / m * w
    U, V = np.fft.rfft2(u), np.fft.rfft2(v); d = (kx * U + ky * V) / k2; u = np.fft.irfft2(U - kx * d, (N, N)).astype(np.float32) * .985; v = np.fft.irfft2(V - ky * d, (N, N)).astype(np.float32) * .985
    if i % 2 == 0:
        t = i / 127; e = np.clip((C - 3 - np.maximum(abs(X - C), abs(Y - C))) / 16, 0, 1)
        al = np.clip(ink * 1.5 * (1 - t ** 1.7) - .10 * t, 0, 1) * e
        gy, gx = np.gradient(gaussian_filter(ink, 1.5)); lum = np.clip(.62 + 2.6 * gy + 1.2 * gx + .25 * ink, .25, 1)         # lit from above, so it has a round side
        q = np.dstack([lum, lum, lum, al]); q = q.reshape(128, 2, 128, 2, 4).mean((1, 3)); y, x = divmod(f, 8); sheet[y * 128:y * 128 + 128, x * 128:x * 128 + 128] = (q * 255).astype(np.uint8); f += 1
Image.fromarray(sheet, "RGBA").save(f"{OUT}/Mist.png")
