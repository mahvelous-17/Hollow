--!strict
--[[
	The bodies of those who devour (Devours), one per kagune, in the format of Poses, which plays them.
	Pure data. The Aristocrat's is in AristocratPoses.ACTS: his arm and blade are solved there.
	The arms belong to the kagune: what is a gesture here is a stab there, on the same beat.
]]

type Joints = { [string]: { number } }
type Key = { t: number, ease: string?, joints: Joints }

-- waist and neck pitch, how far the chest turns (plus: right side back), and how low the hips are
local function body(waist: number, neck: number, turn: number, low: number, arms: Joints): Joints
	local joints: Joints = {
		Root = { 0, turn * 0.3, 0, 0, -low, 0 }, Waist = { waist, turn, 0 }, Neck = { neck, -turn, 0 },
		RightHip = { 26 * low + 10, 0, 6 }, RightKnee = { -46 * low - 14, 0, 0 }, LeftHip = { -8, 0, -6 }, LeftKnee = { -34 * low - 8, 0, 0 },
	}
	for name, j in arms do
		joints[name] = j
	end
	return joints
end
local function arms(right: { number }, rightElbow: number, left: { number }, leftElbow: number): Joints
	return { RightShoulder = right, RightElbow = { rightElbow, 0, 0 }, LeftShoulder = left, LeftElbow = { leftElbow, 0, 0 } }
end

return {
	-- a hand thrown forward with each arm, then both raised with the body
	FeastMarrow = {
		{ t = 0, joints = {} },
		{ t = 0.17, joints = body(14, -10, -30, 0.1, arms({ 130, 0, 40 }, 50, { 20, 0, -16 }, 30)) },
		{ t = 0.3, ease = "out", joints = body(-24, 12, 30, 0.45, arms({ 66, 0, 0 }, 4, { -20, 0, -30 }, 30)) },
		{ t = 0.5, joints = body(-4, 4, 40, 0.3, arms({ 50, 0, 6 }, 20, { 130, 0, -44 }, 54)) },
		{ t = 0.65, ease = "out", joints = body(-32, 16, -20, 0.7, arms({ 56, 0, 14 }, 14, { 66, 0, 0 }, 4)) },
		{ t = 0.82, ease = "sine", joints = body(-30, 14, -8, 0.7, arms({ 52, 0, 12 }, 16, { 56, 0, -12 }, 16)) },
		{ t = 1.2, ease = "sine", joints = body(10, 6, 0, 0.15, arms({ 104, 0, 28 }, 26, { 104, 0, -28 }, 26)) },
		{ t = 1.44, ease = "sine", joints = body(14, 4, 0, 0.12, arms({ 110, 0, 32 }, 22, { 110, 0, -32 }, 22)) },
		{ t = 1.54, ease = "out", joints = body(24, -10, 0, 0.1, arms({ 40, 0, 84 }, 20, { 40, 0, -84 }, 20)) },
		{ t = 1.85, joints = {} },
	},
	-- hardly moves; the hands wring as the tails do
	FeastMyriad = {
		{ t = 0, joints = {} },
		{ t = 0.26, ease = "out", joints = body(-12, 14, 16, 0.2, arms({ 10, 0, 34 }, 14, { 4, 0, -14 }, 20)) },
		{ t = 0.44, ease = "out", joints = body(-16, 16, -16, 0.3, arms({ 6, 0, 24 }, 14, { 10, 0, -34 }, 14)) },
		{ t = 0.64, ease = "out", joints = body(-26, 24, 0, 0.5, arms({ 70, 0, -8 }, 60, { 70, 0, 8 }, 60)) },
		{ t = 1, ease = "sine", joints = body(-22, 20, 22, 0.5, arms({ 78, 0, -22 }, 78, { 62, 0, 20 }, 50)) },
		{ t = 1.4, ease = "sine", joints = body(-24, 22, -26, 0.55, arms({ 62, 0, -20 }, 50, { 78, 0, 22 }, 78)) },
		{ t = 1.54, ease = "out", joints = body(16, -6, 0, 0.2, arms({ 24, 0, 60 }, 12, { 24, 0, -60 }, 12)) },
		{ t = 1.85, joints = {} },
	},
	-- leans over it as the wings close, arms folded in, and opens with them
	FeastLantern = {
		{ t = 0, joints = {} },
		{ t = 0.18, joints = body(16, -6, -20, 0, arms({ 40, 0, 70 }, 20, { 10, 0, -20 }, 20)) },
		{ t = 0.32, ease = "out", joints = body(-14, 6, 22, 0.25, arms({ 70, 0, -20 }, 50, { 0, 0, -30 }, 20)) },
		{ t = 0.52, joints = body(4, 0, 26, 0.1, arms({ 60, 0, -18 }, 60, { 40, 0, -70 }, 20)) },
		{ t = 0.68, ease = "out", joints = body(-26, 10, 0, 0.5, arms({ 58, 0, -30 }, 84, { 58, 0, 30 }, 84)) },
		{ t = 1.38, ease = "sine", joints = body(-34, 14, 0, 0.7, arms({ 50, 0, -34 }, 96, { 50, 0, 34 }, 96)) },
		{ t = 1.52, ease = "out", joints = body(26, 14, 0, 0, arms({ 30, 0, 96 }, 8, { 30, 0, -96 }, 8)) },
		{ t = 1.85, joints = {} },
	},
	-- fists are the kagune here: these are the blows
	FeastBellwether = {
		{ t = 0, joints = {} },
		{ t = 0.22, joints = body(22, -14, -26, 0, arms({ 184, 0, 14 }, 50, { 40, 0, -20 }, 60)) },
		{ t = 0.34, ease = "out", joints = body(-40, 30, 14, 0.7, arms({ 72, 0, -14 }, 0, { 10, 0, -30 }, 60)) },
		{ t = 0.54, joints = body(-16, 10, 34, 0.75, arms({ 48, 0, 0 }, 4, { 184, 0, -14 }, 50)) },
		{ t = 0.68, ease = "out", joints = body(-44, 34, 0, 0.75, arms({ 74, 0, -10 }, 0, { 74, 0, 10 }, 0)) },
		{ t = 1.4, ease = "sine", joints = body(-44, 32, 0, 0.8, arms({ 74, 0, -8 }, 2, { 74, 0, 8 }, 2)) },
		{ t = 1.54, ease = "out", joints = body(10, 0, 0, 0.2, arms({ 60, 0, 40 }, 60, { 60, 0, -40 }, 60)) },
		{ t = 1.85, joints = {} },
	},
	-- on one knee over the body
	FeastStormline = {
		{ t = 0, joints = {} },
		{ t = 0.15, joints = body(10, 0, -30, 0.6, arms({ 160, 0, 20 }, 70, { 30, 0, -20 }, 40)) },
		{ t = 0.26, ease = "out", joints = body(-40, 26, 20, 1.15, arms({ 64, 0, -16 }, 0, { 0, 0, -40 }, 40)) },
		{ t = 0.42, joints = body(-22, 14, 36, 1.2, arms({ 44, 0, 0 }, 0, { 160, 0, -20 }, 70)) },
		{ t = 0.54, ease = "out", joints = body(-42, 28, 0, 1.2, arms({ 68, 0, -20 }, 0, { 68, 0, 20 }, 0)) },
		{ t = 1.36, ease = "sine", joints = body(-40, 38, 0, 1.2, arms({ 66, 0, -18 }, 2, { 66, 0, 18 }, 2)) },
		{ t = 1.5, ease = "out", joints = body(20, 10, 0, 0.5, arms({ 70, 0, 84 }, 10, { 70, 0, -84 }, 10)) },
		{ t = 1.85, joints = {} },
	},
	-- stands over it, bent under the tail, and rocks with every stroke
	FeastExecutioner = {
		{ t = 0, joints = {} },
		{ t = 0.16, joints = body(-6, 4, 0, 0.1, arms({ 20, 0, 40 }, 30, { 20, 0, -40 }, 30)) },
		{ t = 0.28, ease = "out", joints = body(-34, 24, 6, 0.4, arms({ -30, 0, 34 }, 14, { -30, 0, -34 }, 14)) },
		{ t = 0.52, joints = body(10, 0, 0, 0, arms({ 30, 0, 50 }, 40, { 30, 0, -50 }, 40)) },
		{ t = 0.72, ease = "out", joints = body(-50, 34, 0, 0.8, arms({ -50, 0, 40 }, 6, { -50, 0, -40 }, 6)) },
		{ t = 0.94, ease = "sine", joints = body(-38, 28, 0, 0.6, arms({ -34, 0, 38 }, 14, { -34, 0, -38 }, 14)) },
		{ t = 1.12, ease = "sine", joints = body(-48, 32, 0, 0.75, arms({ -46, 0, 40 }, 8, { -46, 0, -40 }, 8)) },
		{ t = 1.36, ease = "sine", joints = body(-40, 28, 0, 0.65, arms({ -36, 0, 38 }, 12, { -36, 0, -38 }, 12)) },
		{ t = 1.52, ease = "out", joints = body(14, 8, 0, 0.1, arms({ 20, 0, 34 }, 34, { 20, 0, -34 }, 34)) },
		{ t = 1.85, joints = {} },
	},
	-- hangs off the wing: it does the work
	FeastOmen = {
		{ t = 0, joints = {} },
		{ t = 0.16, joints = body(10, -20, -24, 0.1, arms({ -10, 0, 20 }, 10, { 14, 0, -10 }, 30)) },
		{ t = 0.3, ease = "out", joints = body(-30, -10, 26, 0.4, arms({ -34, 0, 24 }, 6, { 30, 0, 4 }, 20)) },
		{ t = 0.5, joints = body(26, -30, -10, 0, arms({ -20, 0, 34 }, 10, { -20, 0, -34 }, 10)) },
		{ t = 0.7, ease = "out", joints = body(-30, 4, 10, 0.5, arms({ 10, 0, 24 }, 6, { 24, 0, -18 }, 6)) },
		{ t = 1.36, ease = "sine", joints = body(-34, -8, 4, 0.6, arms({ 16, 0, 16 }, 4, { 30, 0, -12 }, 4)) },
		{ t = 1.54, ease = "out", joints = body(12, -24, -8, 0.1, arms({ -20, 0, 30 }, 10, { 6, 0, -24 }, 24)) },
		{ t = 1.85, joints = {} },
	},
} :: { [string]: { Key } }
