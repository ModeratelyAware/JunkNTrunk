-- A grouped slot disappearing is only a candidate pickup. Confirm it against
-- carried inventory, consuming each quantity increase at most once.
local _, S = ...
local pending = {}
local GRACE = 2

local function BagCount(id)
	local get = (C_Item and C_Item.GetItemCount) or GetItemCount
	if not get then return end
	local ok, count = pcall(get, id, false, false, false, false)
	if ok and not (issecretvalue and issecretvalue(count)) and type(count) == "number" then
		return count
	end
end

-- Snapshot once per item ID before the first LootSlot call in a window.
function S.ObserveInventory(info, baselines)
	if not (IsInGroup and IsInGroup()) then return end
	local id = info.id
	if not baselines[id] then
		-- Never spend a later window's pickup on an older unconfirmed claim.
		pending[id] = nil
		baselines[id] = { count = BagCount(id) }
	end
	info.inventory = baselines[id]
end

local function Reconcile(id, deliver)
	local claims = pending[id]
	if not claims then return end
	local now, count = GetTime(), BagCount(id)
	local i = 1
	while i <= #claims do
		local item = claims[i]
		local baseline = item.inventory
		if now > item.deadline or item.session ~= S.session or not S.Running(S.session) then
			table.remove(claims, i)
		elseif count and count >= baseline.count + item.quantity then
			baseline.count = baseline.count + item.quantity
			table.remove(claims, i)
			deliver(item)
		else
			i = i + 1
		end
	end
	if #claims == 0 then pending[id] = nil end
end

function S.ConfirmPickup(item, deliver)
	if not item.inventory then
		if not (IsInGroup and IsInGroup()) then deliver(item) end
		return
	end
	if not item.inventory.count then return end
	local id = item.id
	local claims = pending[id] or {}
	pending[id] = claims
	item.deadline = GetTime() + GRACE
	claims[#claims + 1] = item
	Reconcile(id, deliver)
	if pending[id] then
		C_Timer.After(GRACE, function()
			if pending[id] ~= claims then return end
			Reconcile(id, deliver)
			-- Expire this claim even if the timer fired exactly on the boundary.
			for i, candidate in ipairs(claims) do
				if candidate == item then table.remove(claims, i); break end
			end
			if #claims == 0 then pending[id] = nil end
		end)
	end
end

function S.InventoryUpdated(deliver)
	for id in pairs(pending) do Reconcile(id, deliver) end
end
