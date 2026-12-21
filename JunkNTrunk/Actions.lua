-- Character lifetime and actions shared by the window, minimap and commands.
local _, S = ...

local function ValidAutoloot(value)
	return value == "0" or value == "1"
end

function S.LoadCharacter()
	JunkNTrunkCharDB = type(JunkNTrunkCharDB) == "table" and JunkNTrunkCharDB or {}
	local char = JunkNTrunkCharDB
	local old = type(char.settings) == "table" and char.settings or {}
	if not ValidAutoloot(char.autoLootWas) then
		char.autoLootWas = ValidAutoloot(old.autoLootWas) and old.autoLootWas or nil
	end
	old.autoLootWas = nil
	-- Move history out before promoting the first character's preferences.
	if type(char.history) ~= "table" then
		char.history = { junk = old.junk, seq = old.seq }
	end
	old.junk, old.seq = nil, nil
	if type(JunkNTrunkDB) ~= "table" or type(JunkNTrunkDB.settings) ~= "table" then
		JunkNTrunkDB = { settings = old }
	elseif S.ValidThreshold(JunkNTrunkDB.settings.threshold) then
		-- Retain the former shared amount as a one-time seed for each character.
		JunkNTrunkDB.initialThreshold = JunkNTrunkDB.settings.threshold
	end
	if not S.ValidThreshold(char.threshold) then
		char.threshold = S.ValidThreshold(old.threshold) and old.threshold or JunkNTrunkDB.initialThreshold
	end
	JunkNTrunkDB.settings.threshold = nil
	S.Init(JunkNTrunkDB.settings, char.history, char)
	char.settings = nil
	char.session = type(char.session) == "table" and char.session or S.NewSession(time())
	S.session = S.UpgradeSession(char.session)
	S.layout = { window = S.db.window, minimap = S.db.minimap }
end

-- Filtering is account-wide. The preference we temporarily override belongs
-- to the current character and must survive reloads and repeated takeovers.
function S.BlizzardAutoloot()
	local current = GetCVar("autoLootDefault")
	if ValidAutoloot(current) then return current == "1" end
end

function S.TakeOverAutoloot()
	local current = GetCVar("autoLootDefault")
	if not ValidAutoloot(current) then return end
	if not S.character.autoLootWas then S.character.autoLootWas = current end
	if current == "1" then SetCVar("autoLootDefault", "0") end
end

local function GiveBackAutoloot()
	local original = S.character.autoLootWas
	if not original then return end
	if GetCVar("autoLootDefault") ~= original then SetCVar("autoLootDefault", original) end
	if GetCVar("autoLootDefault") == original then S.character.autoLootWas = nil end
end

function S.SyncAutoloot()
	-- A previous account-wide backup has no character identifier.
	if S.db.autoLootWas == "1" then
		S.Print("The old Auto Loot backup was shared. After /jnt off, check Blizzard Auto Loot on each character you played before this update.")
	end
	S.db.autoLootWas = nil
	if S.db.enabled then S.TakeOverAutoloot() else GiveBackAutoloot() end
end

-- Optional callbacks keep actions usable without a window or a game client.
function S.Changed()
	if S.OnChanged then S.OnChanged() end
end

-- Only changes to pickup policy invalidate decisions in the current window.
local function SetPolicyValue(settings, key, value)
	if settings[key] == value then return end
	settings[key] = value
	if S.OnLootPolicyChanged then S.OnLootPolicyChanged() end
end

function S.SetEnabled(on)
	SetPolicyValue(S.db, "enabled", not not on)
	S.SyncAutoloot()
	if on and S.WarnLootConflicts then S.WarnLootConflicts() end
	S.Changed()
end

function S.SetThreshold(copper)
	if not S.ValidThreshold(copper) then return false end
	SetPolicyValue(S.character, "threshold", copper)
	S.Changed()
	return true
end

function S.ResetSession()
	JunkNTrunkCharDB.session = S.NewSession(time())
	S.session = JunkNTrunkCharDB.session
	S.Changed()
end

function S.TogglePause()
	S.ToggleSession(S.session, time())
	S.Changed()
end

-- list = "keep", "skip" or nil (back to the price rule)
function S.SetList(id, list)
	if list ~= nil and list ~= "keep" and list ~= "skip" then return false end
	if type(id) ~= "number" or id <= 0 or id > 2147483647 or id % 1 ~= 0 then return false end
	local previous = S.RuleFor(id)
	S.db.keep[id], S.db.skip[id] = nil, nil
	if list then S.db[list][id] = true end
	if previous ~= list and S.OnLootPolicyChanged then S.OnLootPolicyChanged() end
	S.Changed()
	return true
end

function S.ClearJunk()
	S.ClearLog()
	S.Changed()
end

function S.RemoveJunk(id)
	S.history.junk[id] = nil
	S.Changed()
end

function S.SetSource(source)
	if not S.ValidSource(source) then return false end
	SetPolicyValue(S.db, "source", source)
	S.Changed()
	return true
end

function S.SetQuality(q)
	if not S.ValidQuality(q) then return false end
	SetPolicyValue(S.db, "keepQuality", q)
	S.Changed()
	return true
end

local switches = { report = true, debug = true, gatherAll = true, keepUnpriced = true }
function S.ToggleOption(key)
	if not switches[key] then return end
	if key == "gatherAll" or key == "keepUnpriced" then
		SetPolicyValue(S.db, key, not S.db[key])
	else
		S.db[key] = not S.db[key]
	end
	S.Changed()
	return S.db[key]
end
