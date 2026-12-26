# Last step of the Stormline bake: rays that slipped between two thin plates, or met the far side
# of one, leave black specks in the maps. Give each one the nearest good pixel; the empty space between islands is filled the
# same way, which also keeps dark seams out of the smaller mipmaps. Safe to run again.
#   python blender/stormline_holes.py <kit dir>
import glob, os, sys
import numpy as np
from PIL import Image
from scipy import ndimage as nd

for f in sorted(glob.glob(os.path.join(sys.argv[1], "Storm*_color.png"))):
    black = np.asarray(Image.open(f).convert("RGB")).max(2) < 8
    inward = np.asarray(Image.open(f.replace("_color", "_normal")).convert("RGB"))[..., 2] < 135
    miss = nd.binary_dilation(black | inward)
    at = nd.distance_transform_edt(miss, return_distances=False, return_indices=True)
    for kind in ("color", "normal", "rough", "glow", "metal"):
        path = f.replace("_color", "_" + kind)
        Image.fromarray(np.asarray(Image.open(path))[at[0], at[1]]).save(path)
    print(os.path.basename(f), "filled", round(float(miss.mean()), 3))
