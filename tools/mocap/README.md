# Motion capture to Motion.luau

Turns recordings from the Carnegie Mellon motion capture database (mocap.cs.cmu.edu, free to copy, modify and
redistribute) into the rows in `CharacterController/Motion.luau`.

1. `pip install numpy scipy h5py mujoco pillow` and `pip install --no-deps dm_control`
2. Download `https://storage.googleapis.com/dm_control/cmu_2020_dfe3e9e0.h5` (477 MB, do not commit it) and set `CMU_H5` to its path.
3. `python view.py` draws clips on a blocky body as `v.png`. `python emit.py` writes `rows.txt`.

`rt.py` finds one stride, copies limb directions to the R15 joints, averages left with right, and fits sine waves.
One value is adjusted by hand afterwards: the constant of the run's elbow is 1700, not 2032, so the arms open up a little.
