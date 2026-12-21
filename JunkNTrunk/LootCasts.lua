-- One player interaction can explain one loot window. Keep the sent event
-- because the loot window can arrive before spell completion.
local _, S = ...
local GATHER_SPELLS = { 2575, 1245608, 2366, 8617, 7620, 13262 } -- mining x2, herb gathering, skinning, fishing, disenchant
local GATHER_WINDOW, LOOT_DELAY = 10, 2
local gatherByID, gatherByName = {}, {}
local PICK_POCKET = 921
local pending, claimed
local function IsSecret(v) return issecretvalue and issecretvalue(v) end
local function SpellName(id)
	local ok, name
	if C_Spell and C_Spell.GetSpellName then ok, name = pcall(C_Spell.GetSpellName, id)
	elseif GetSpellInfo then ok, name = pcall(GetSpellInfo, id) end
	if ok and type(name) == "string" and not IsSecret(name) then return name end
end
function S.BuildGatherSpells()
	for _, id in ipairs(GATHER_SPELLS) do
		gatherByID[id] = id
		local name = SpellName(id)
		if name then gatherByName[name] = id end
	end
end

-- Name alone cannot identify a corpse. Only use a GUID when a visible unit
-- matches the cast target and there is no conflicting same-name candidate.
local function TargetGUID(target)
	if not UnitName or not UnitGUID or IsSecret(target) or not target or target == "" then return end
	local found
	for _, unit in ipairs({ "mouseover", "target" }) do
		local name = UnitName(unit)
		if not IsSecret(name) and name == target then
			local guid = UnitGUID(unit)
			if not IsSecret(guid) and guid then
				if found and found ~= guid then return end
				found = guid
			end
		end
	end
	return found
end

function S.StartLootCast(unit, target, cast, spellID)
	if unit ~= "player" or IsSecret(spellID) then return end
	if spellID == 3365 or spellID == 1236393 then
		pending = nil -- opening a chest
		return
	end
	local id = spellID == PICK_POCKET and PICK_POCKET or gatherByID[spellID] or gatherByName[SpellName(spellID) or ""]
	if not id then return end
	if IsSecret(cast) then cast = nil end
	local duration = id == PICK_POCKET and LOOT_DELAY or GATHER_WINDOW
	pending = { cast = cast, spell = spellID, id = id, expires = GetTime() + duration }
	if id == PICK_POCKET or id == 8617 then pending.target = TargetGUID(target) end
end

function S.EndLootCast(unit, cast, spellID, succeeded)
	if not pending or unit ~= "player" then return end
	if IsSecret(cast) then cast = nil end
	if cast and pending.cast then
		if cast ~= pending.cast then return end
	elseif IsSecret(spellID) or spellID ~= pending.spell then
		return
	end
	if succeeded then
		-- Allow one short delay after a confirmed cast, even for a slow gather.
		if not pending.succeeded and cast and pending.cast then
			pending.succeeded = true
			pending.expires = GetTime() + LOOT_DELAY
		end
	else
		pending = nil
	end
end

-- LOOT_READY can be empty. Keep the original hint until slots are readable
-- so a late failure or a different source can still invalidate it.
function S.BeginLootCastWindow()
	claimed = pending
end

function S.CloseLootCastWindow()
	if pending == claimed then pending = nil end
	claimed = nil
end

function S.TakeLootCast()
	local hint = pending == claimed and claimed
	S.CloseLootCastWindow()
	if not hint or GetTime() > hint.expires then return end
	if hint.id == PICK_POCKET or hint.id == 8617 then
		for slot = 1, GetNumLootItems() do
			local guid, ambiguous = S.SlotSource(slot)
			if ambiguous or (guid and hint.target and guid ~= hint.target) then return end
			if guid and not (guid:match("^Creature%-") or guid:match("^Vehicle%-")) then return end
		end
	end
	return hint.id, hint.id == PICK_POCKET
end
