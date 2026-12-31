# Flame flipbook for the Lantern Moth, taken from a small 2D fire simulation.
#
#   python blender/flame_sim.py <out.png>
#
# Writes an 8 x 8 sheet (128 px cells): one tongue of a fire that is already
# burning, until its fuel is cut and it tears apart (starting cold gives mushroom clouds).
# RGB is brightness by temperature (the game tints it), alpha is how much fire there is.
# Needs numpy, scipy and Pillow only.
import sys
import numpy as np
from PIL import Image
from scipy import ndimage as ndi

N, CELL, GRID = 192, 128, 8
FRAMES, STEPS, WARM = GRID * GRID, 2, 90
SEED = 11

yy, xx = np.mgrid[0:N, 0:N].astype(np.float32)
kx = np.fft.rfftfreq(N) * 2 * np.pi
ky = np.fft.fftfreq(N)[:, None] * 2 * np.pi
K2 = kx ** 2 + ky ** 2
K2[0, 0] = 1


def advect(f, u, v, dt):
    return ndi.map_coordinates(f, [yy - dt * v, xx - dt * u], order=1, mode="constant")


def project(u, v):
    U, V = np.fft.rfft2(u), np.fft.rfft2(v)
    d = (kx * U + ky * V) / K2
    return np.fft.irfft2(U - kx * d, s=(N, N)), np.fft.irfft2(V - ky * d, s=(N, N))


def simulate():
    rng = np.random.default_rng(SEED)
    u, v, heat, fuel = (np.zeros((N, N), np.float32) for _ in range(4))
    v -= 1.2 * np.exp(-((xx - N / 2) / 46) ** 2)
    base = N * 0.86  # rows count downward, so fire rises toward row 0
    frames = []
    total = FRAMES * STEPS
    for step in range(-WARM, total):
        t = step / total
        feed = np.clip((0.88 - t) / 0.55, 0, 1)
        if feed > 0:
            cx = N * (0.5 + 0.035 * np.sin(step * 0.11) + 0.02 * np.sin(step * 0.29))
            blob = np.exp(-(((xx - cx) / 40) ** 2 + ((yy - base) / 15) ** 2) ** 1.5)
            rough = ndi.gaussian_filter(rng.standard_normal((N, N)), 6) * 11
            blob = blob * np.clip(0.75 + rough, 0, 1.6) * feed
            heat = np.maximum(heat, blob)
            fuel = np.maximum(fuel, blob)
        v -= 0.16 * heat  # buoyancy
        # vorticity confinement keeps the small curls that make fire read as fire
        w = np.gradient(v, axis=1) - np.gradient(u, axis=0)
        gy, gx = np.gradient(np.abs(w))
        m = np.sqrt(gx * gx + gy * gy) + 1e-5
        u += 0.22 * gy / m * w
        v -= 0.22 * gx / m * w
        gust = ndi.gaussian_filter(rng.standard_normal((N, N)), 9) * 2.6
        u += gust * np.clip(heat * 3, 0, 1)
        u, v = project(u, v)
        u, v = advect(u, u, v, 1) * 0.992, advect(v, u, v, 1) * 0.992
        heat = advect(heat, u, v, 1)
        fuel = advect(fuel, u, v, 1)
        heat = np.clip(heat * 0.982 - 0.0055, 0, None)
        fuel = np.clip(fuel * 0.984 - 0.0050, 0, None)
        if step >= 0 and step % STEPS == STEPS - 1:
            frames.append((heat.copy(), fuel.copy()))
    return frames


def main(path):
    sheet = np.zeros((GRID * CELL, GRID * CELL, 4), np.float32)
    edge = np.minimum.reduce([xx, yy, N - 1 - xx, N - 1 - yy]) / (N * 0.10)
    edge = np.clip(edge, 0, 1)
    edge = edge * edge * (3 - 2 * edge)
    # the foot melts away, so sprites laid along a rib merge into one fire
    foot = np.clip((N * 0.93 - yy) / (N * 0.24), 0, 1)
    edge = edge * foot * foot * (3 - 2 * foot)
    for i, (heat, fuel) in enumerate(simulate()):
        a = np.clip(fuel * 1.35, 0, 1) ** 1.3 * edge
        lum = np.clip(0.22 + 0.80 * np.clip(heat * 1.05, 0, 1) ** 1.6, 0, 1)
        cell = [np.asarray(Image.fromarray(f.astype(np.float32)).resize((CELL, CELL), Image.LANCZOS)) for f in (lum, a)]
        r, c = divmod(i, GRID)
        block = sheet[r * CELL:(r + 1) * CELL, c * CELL:(c + 1) * CELL]
        block[..., :3] = cell[0][..., None]
        block[..., 3] = cell[1]
    Image.fromarray((np.clip(sheet, 0, 1) * 255).astype(np.uint8)).save(path)


if __name__ == "__main__":
    main(sys.argv[1])
