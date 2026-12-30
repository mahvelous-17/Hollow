# Walking and running from the front

Written 30 December 2026, after Aaron said the walk and run still looked robotic from the front.

## Why ours looked robotic
From the side, a stride is all forward and back. From the front, that movement points at the camera and nearly disappears. What is left is what happens side to side, and we had almost none of it: each foot stayed in its own lane, slightly wider than the hip, and the hips never tilted. The legs read as two pistons under a box.

## What real people do
Measured from the Carnegie Mellon motion capture recordings we already had: 72 runs by 10 people and 70 walks by 12 people. Values are the middle person's average, so treat them as a guide. No recording is used in the game; we key our own poses.

| Seen from the front | Real run | Real walk | Ours before | Ours now, sprint / walk |
| --- | --- | --- | --- | --- |
| Hip joint to midline, in leg lengths | about 0.14 | about 0.14 | 0.29 (blocky body) | 0.29 |
| Foot to midline while standing on it | 0.04 to 0.09 | 0.06 to 0.08 | 0.32 | about 0.17 / 0.18 |
| Foot swings outward passing the other leg | yes, slightly | slightly | no | yes |
| Hips tilt, total | 11° | 12° | 0° | 11° / 8° |
| Trunk leans over the standing leg, total | 6° | 3° | 7° sprint | 13° / 9° |
| Elbow away from the ribs, arm behind to arm in front | 6° to 25° | 5° to 17° | 16° to 8°, the wrong way round | 12° to 19° / 5° to 11° |
| Shoulders turn, total | 21° | 8° | 46° sprint | 46° / 20° |

Leans and turns are larger than life on purpose: a blocky body hides small ones.

Other sources agree:
- [The coordinated movement of the spine and pelvis during running](https://salford-repository.worktribe.com/OutputFile/1495107): the trunk leans toward the standing leg while the hips drop on the other side.
- [Animating the run cycle](https://www.gamedeveloper.com/art/animating-the-run-cycle): shoulders oppose the hips, and the head follows a few frames after the foot lands.
- [Animating a walk cycle from the front](https://www.the-flying-animator.com/walk-cycle-front.html): men usually walk with their legs further apart, and crossing the legs with swinging hips reads as a runway walk.
- [Normative running kinematics](https://pmc.ncbi.nlm.nih.gov/articles/PMC11299315/): the hips drop about 6° on the unsupported side.

## Rules for Hollow
- Feet land under the body but **never on or across the midline**, and hip tilt stays under about 6° each way. More than that is the look Aaron called girly.
- The front elbow opens outward and the hand comes in, but the forearm stays on its own side of the chest.
- Judge every animation from the front first.

## Walk and jog are different animations
A walk always has a foot on the ground; a run has a moment in the air. Real walkers cover about 1.4 leg lengths a stride, so at the old 13 studs a second our legs would have needed more than 5 strides a second. That is why normal movement is now 8.75 studs a second (`StrollSpeed` in `Config`). At that speed it takes long strides, 1.3 a second, with a very short, low moment in the air between steps.
