-- Optional Auctionator and game price providers. The core owns valuation policy.
local addonName, S = ...
-- This client dropped the old item globals: use C_Item, falling back for older clients.
local GetItemInfo = (C_Item and C_Item.GetItemInfo) or GetItemInfo

function S.ItemID(link)
	return link and tonumber(link:match("item:(%d+)"))
end

function S.AHPrice(link, id)
	local api = Auctionator and Auctionator.API and Auctionator.API.v1
	if not api then return nil end
	local ok, p
	if link and api.GetAuctionPriceByItemLink then
		ok, p = pcall(api.GetAuctionPriceByItemLink, addonName, link)
		if ok and type(p) == "number" then return p end
	end
	if id and api.GetAuctionPriceByItemID then
		ok, p = pcall(api.GetAuctionPriceByItemID, addonName, id)
		if ok and type(p) == "number" then return p end
	end
	return nil
end

local function VendorPrice(link)
	local name, _, _, _, _, _, _, _, _, _, p = GetItemInfo(link)
	if type(p) == "number" then return p, true end
	local api = Auctionator and Auctionator.API and Auctionator.API.v1
	if link and api and api.GetVendorPriceByItemLink then
		local ok, v = pcall(api.GetVendorPriceByItemLink, addonName, link)
		if ok and type(v) == "number" then return v, name ~= nil end
	end
	return nil, name ~= nil
end

-- Missing client data is not a zero price. Only cache completed snapshots.
function S.PriceItem(info, final)
	if info.priced then return end
	local loaded
	info.vendor, loaded = VendorPrice(info.link)
	local useAH = info.quality ~= 0 and (info.session or S.db.source ~= "vendor")
	if useAH then info.ah = S.AHPrice(info.link, info.id) end
	if info.session then info.value = S.LootValue(info) end
	if not loaded then
		info.waitingFor = "item"
	elseif not final and useAH and not info.ah and Auctionator and Auctionator.API
		and Auctionator.API.v1 and not Auctionator.Database then
		info.waitingFor = "auction"
	else
		info.waitingFor, info.priced = nil, true
	end
end

-- One request and one deadline per item ID. No background polling.
local loads = {}

function S.CancelPrice(info)
	local batch = loads[info.id]
	if not batch then return end
	batch.items[info] = nil
	if not next(batch.items) then loads[info.id] = nil end
end

local function Resolve(id, batch, final)
	if loads[id] ~= batch then return end
	for info, callback in pairs(batch.items) do
		local ok, err = pcall(S.PriceItem, info, final)
		if not ok then info.priceError = err end
		if final or not ok or info.priced then
			S.CancelPrice(info)
			callback(info)
		end
	end
end

function S.AwaitPrice(info, callback)
	local id = info.id
	if loads[id] then
		loads[id].items[info] = callback
		return
	end
	local batch = { items = { [info] = callback } }
	loads[id] = batch
	if info.waitingFor == "item" and C_Item and C_Item.RequestLoadItemDataByID then
		pcall(C_Item.RequestLoadItemDataByID, id)
	end
	C_Timer.After(info.waitingFor == "auction" and 0.35 or 1, function()
		Resolve(id, batch, true)
	end)
end

function S.ItemDataReceived(id, success)
	local batch = loads[id]
	if not batch or batch.scheduled then return end
	-- Item requests can notify synchronously inside a scan.
	batch.scheduled = true
	C_Timer.After(0, function()
		batch.scheduled = nil
		Resolve(id, batch, success == false)
	end)
end
