--!strict
--[[
	Aristocrat's five courses: every number, shared by server and client.

	A course is a KIND of attack, not a single hit: an M1 string is one, however many of its cuts land.
	A kind that is not on the table yet fills a plate. The same kind twice in a row clears the table and
	starts again with that one. Blocked hits are not served.
	  R  Palate         a short parry. What it catches is answered at once. Missed, he stands open
	  Z  Sleight        drops his own swing before it lands, so that another can start
	  X  Carve          the sword grows for one wide cut that breaks a block. Spends every plate
	  V  Grand Banquet  for a while, each hit that is not the one before it lands a second cut

	Character attributes, set by CombatService.Course:
	  Courses       string  the kinds on the table, in the order they came: "Cuts,Air"
	  CoursesUntil  number  server time the table is cleared
	  BanquetUntil  number  server time the banquet ends
]]
local C = {
	MOST = 5,
	TIME = 12, -- seconds the plates stay after the last one served

	-- the places on the table, left to right (CourseBar)
	ORDER = { "Cuts", "Finish", "Air", "Thrust", "Parry" },
	-- which kind a blow is. Carve and the second cuts are none: they fill nothing
	KIND = {
		Incision = "Cuts", Dissection = "Cuts", Delicacy = "Cuts",
		FinalCourse = "Finish",
		Aperitif = "Air", Digestif = "Air",
		Elegance = "Thrust",
		Riposte = "Parry", -- served when the parry catches, whether the answer lands or not
	} :: { [string]: string },

	PALATE_FROM = 0.05, -- the parry is up from here
	PALATE_TO = 0.4, -- to here
	PALATE_OPEN = 0.45, -- seconds he can do nothing after a parry that caught nothing
	PALATE_SAFE = 0.25, -- untouchable while the answer is on its way

	-- what Sleight can drop, and how close to its hit it still can
	DROPS = { Incision = true, Dissection = true, Delicacy = true, FinalCourse = true, Aperitif = true, Elegance = true, Carve = true } :: { [string]: boolean },
	SLEIGHT_LATEST = 0.03,

	CARVE_DAMAGE = 8,
	CARVE_EACH = 2, -- damage for each plate
	CARVE_REACH = 11, -- studs
	CARVE_REACH_EACH = 1.6,
	CARVE_LONGER = 0.3, -- how much longer the blade grows, as a share of itself
	CARVE_LONGER_EACH = 0.19,

	BANQUET_TIME = 8,
	BANQUET_SHARE = 0.35, -- of the first cut's damage
	BANQUET_AFTER = 0.22, -- seconds between the two
}

-- order: the kinds on the table. string: the attack or the M1 string that `last` was served in
export type Table = { order: { string }, last: string?, string: number, over: number }

function C.new(): Table
	return { order = {}, last = nil, string = 0, over = 0 }
end

--- A blow landed. Returns "served", "cleared" or nil when nothing changed.
function C.serve(t: Table, moveId: string, stringId: number, now: number): string?
	local kind = C.KIND[moveId]
	if not kind then
		return nil
	end
	if t.over <= now then
		t.order, t.last = {}, nil
	end
	t.over = now + C.TIME
	-- the further hits of one string, and both halves of an air combo, are one course
	if t.last == kind and t.string == stringId then
		return nil
	end
	local again = t.last == kind
	t.last, t.string = kind, stringId
	if again then
		t.order = { kind }
		return "cleared"
	end
	if table.find(t.order, kind) then
		return nil
	end
	table.insert(t.order, kind)
	return "served"
end

function C.plates(t: Table, now: number): number
	return if t.over > now then #t.order else 0
end

--- Carve takes them all.
function C.spend(t: Table, now: number): number
	local n = C.plates(t, now)
	t.order, t.last, t.over = {}, nil, 0
	return n
end

function C.carveDamage(plates: number): number
	return C.CARVE_DAMAGE + plates * C.CARVE_EACH
end

function C.carveReach(plates: number): number
	return C.CARVE_REACH + plates * C.CARVE_REACH_EACH
end

--- The kinds on a character's table now, from its attributes.
function C.read(model: Model, now: number): { string }
	local list, over = model:GetAttribute("Courses"), model:GetAttribute("CoursesUntil")
	if type(list) ~= "string" or list == "" or type(over) ~= "number" or over <= now then
		return {}
	end
	return list:split(",")
end

--- Seconds of Grand Banquet left.
function C.banquet(model: Model, now: number): number
	local over = model:GetAttribute("BanquetUntil")
	return if type(over) == "number" then math.max(over - now, 0) else 0
end

return C
