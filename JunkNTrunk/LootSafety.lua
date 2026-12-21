-- Eligibility comes before pricing. A slot number alone is not an item identity.
local _, S = ...
local function Secret(value)
	return issecretvalue and issecretvalue(value)
end

local kinds = Enum and Enum.LootSlotType or {}
local ITEM, MONEY, CURRENCY = kinds.Item or 1, kinds.Money or 2, kinds.Currency or 3

function S.LootMethod()
	-- A configured group method cannot reserve loot while playing solo.
	local grouped = IsInGroup and IsInGroup()
	if Secret(grouped) then return "manual" end
	if grouped == false then return "direct" end
	local get = GetLootMethod or (C_PartyInfo and C_PartyInfo.GetLootMethod)
	local method = get and get()
	if Secret(method) then return "manual" end
	if method == "freeforall" or method == 0 then return "direct" end
	if method == "master" or method == 2 or (IsMasterLooter and IsMasterLooter()) then
		return "master"
	end
	if method == "group" or method == "needbeforegreed" or method == 3 or method == 4 then
		return "roll"
	end
	if grouped then
		if method ~= "roundrobin" and method ~= 1 and method ~= "personalloot" and method ~= 5 then
			return "manual"
		end
	end
	return "direct"
end

-- The group cutoff determines who may take the item. The player's price and
-- keep rules only apply after this check, even when the player is master looter.
local function Reserved(method, quality)
	if method ~= "master" and method ~= "roll" then return false end
	local get = GetLootThreshold or (C_PartyInfo and C_PartyInfo.GetLootThreshold)
	local threshold = get and get()
	return Secret(threshold) or type(threshold) ~= "number"
		or type(quality) ~= "number" or quality < 0 or quality >= threshold
end

function S.SlotSource(slot)
	if not GetLootSourceInfo then return nil end
	local guid, _, extra = GetLootSourceInfo(slot)
	if Secret(guid) or Secret(extra) or extra ~= nil then return nil, true end
	if type(guid) == "string" then return guid end
end

function S.ReadSlot(slot, kind, method, scratch, node)
	local _, name, quantity, currency, quality, locked, quest = GetLootSlotInfo(slot)
	if Secret(locked) or Secret(quantity) or Secret(quality) or Secret(quest) or Secret(currency) then
		return { kind = kind, manual = true }
	end
	local guid, ambiguous = S.SlotSource(slot)
	if Secret(name) then name = nil end
	local item = scratch or {}
	item.kind, item.guid, item.name, item.quantity = kind, guid, name, quantity
	item.currency, item.quality, item.quest = currency, quality, quest
	item.link, item.id, item.missingLink = nil, nil, nil
	item.node = node and (not guid or guid:match("^GameObject%-") ~= nil)
	item.manual = ambiguous or locked or method == "manual"
	item.container = guid and guid:match("^Item%-") ~= nil
	if kind == ITEM then
		local link = GetLootSlotLink(slot)
		if not Secret(link) and type(link) == "string" then
			item.link, item.id = link, S.ItemID(link)
		end
		item.manual = item.manual or type(quantity) ~= "number" or quantity < 1
			or (not item.node and Reserved(method, quality)) or Secret(link)
		if not item.id and not item.manual then
			-- Only retry a missing link if the source and display name are stable.
			if guid and name and name ~= "" then item.missingLink = true else item.manual = true end
		end
	elseif kind ~= MONEY and kind ~= CURRENCY then
		item.manual = true
	end
	return item
end

function S.ResolvedLinkMatches(old, current)
	return old.guid == current.guid and old.name == current.name and old.kind == current.kind
		and old.quality == current.quality and old.quantity == current.quantity
		and old.quest == current.quest and not current.manual
end

-- Refresh only identity and eligibility, never prices. A changed slot stays manual.
local scratch = {}
function S.SameSlot(slot, item, method)
	if not item or item.manual or slot > GetNumLootItems() or GetLootSlotType(slot) ~= item.kind then return false end
	local current = S.ReadSlot(slot, item.kind, method or S.LootMethod(), scratch, item.node)
	return not current.manual and current.guid == item.guid and current.link == item.link
		and current.currency == item.currency and current.quantity == item.quantity
		and current.quality == item.quality and current.quest == item.quest
end

function S.CanCredit(item, session)
	if not item or item.manual or item.left or item.counted then return false end
	if not item.requested and not item.observe then return false end
	if not S.Running(session) or item.session ~= session then return false end
	local method = S.LootMethod()
	if method == "manual" then return false end
	if item.kind == ITEM and not item.node and Reserved(method, item.quality) then return false end
	return true
end
