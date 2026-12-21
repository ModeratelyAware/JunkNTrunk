-- Advisory only. Optional addon settings never participate in loot decisions.
local _, S = ...
local warned = {}

local function PackMuleSetting(key)
	local settings = Gargul and Gargul.Settings
	if not settings or type(settings.get) ~= "function" then return nil end
	local ok, value = pcall(settings.get, settings, "PackMule." .. key)
	if ok and type(value) == "boolean" then return value end
end

local function LeatrixSetting(key)
	if type(LeaPlusDB) ~= "table" then return nil end
	if LeaPlusDB[key] == "On" then return true end
	if LeaPlusDB[key] == "Off" then return false end
end

local function Check(report)
	local function option(addon, label, enabled, advice)
		local name = addon .. " > " .. label
		if report then
			local state = enabled == nil and "unknown" or (enabled and "on" or "off")
			S.Print(name .. ": " .. state .. (enabled and ". " .. advice or ""))
		elseif enabled and not warned[name] then
			warned[name] = true
			S.Print(name .. " is on. " .. advice)
		end
	end

	if Gargul and Gargul.PackMule then
		local addon = "Gargul PackMule"
		option(addon, "Auto loot gold", PackMuleSetting("lootGold"),
			"Turn it off to avoid two addons trying to collect the same gold.")
		local advice = "Turn it off to prevent Gargul from picking up items your filters skip."
		option(addon, "Auto confirm loot when solo", PackMuleSetting("autoConfirmSolo"), advice)
		option(addon, "Auto confirm loot when in group", PackMuleSetting("autoConfirmGroup"), advice)
	elseif report then
		S.Print("Gargul PackMule: not detected.")
	end

	if type(LeaPlusDB) == "table" then
		local addon = "Leatrix Plus (saved)"
		option(addon, "Faster auto loot", LeatrixSetting("FasterLooting"),
			"Turn it off if Blizzard autoloot takes skipped items.")
		option(addon, "Disable loot warnings", LeatrixSetting("NoConfirmLoot"),
			"Turn it off to keep binding prompts.")
	elseif report then
		S.Print("Leatrix Plus: no saved settings detected.")
	end
end

function S.WarnLootConflicts()
	if S.db.enabled then Check(false) end
end

function S.CompatibilityReport()
	Check(true)
	S.Print("Blizzard default autoloot: " .. (GetCVar("autoLootDefault") == "1" and "on" or "off") .. ".")
	S.Print("Use /jnt off to leave pickups to Blizzard and other addons.")
end
