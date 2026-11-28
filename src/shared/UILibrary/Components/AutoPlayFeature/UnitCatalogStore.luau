local Catalog = {}
Catalog.__index = Catalog

local function text(value, name)
	assert(type(value) == "string" and value:match("%S"), `{name} must be a non-empty string`)
	return value
end

function Catalog.toImageUri(value)
	if type(value) == "number" then
		if value <= 0 or value % 1 ~= 0 or value > 9007199254740991 then return nil end
		value = string.format("%.0f", value)
	end
	if type(value) ~= "string" then return nil end
	local digits = value:match("^rbxassetid://(%d+)$") or value:match("^(%d+)$")
	return if digits and digits:match("[1-9]") then "rbxassetid://" .. digits else nil
end

function Catalog.new(records)
	assert(type(records) == "table", "UnitCatalog must be an array")
	local self = setmetatable({ units = {}, byId = {} }, Catalog)
	for i, record in ipairs(records) do
		assert(type(record) == "table", "Unit record must be a table")
		local id = text(record.UnitId, "UnitId")
		assert(not self.byId[id], `Duplicate UnitId: {id}`)
		local image = Catalog.toImageUri(record.ImageAssetId)
		if not image then warn(`[MacUI Auto Play] {id}: missing or invalid ImageAssetId`) end
		assert(record.Rarity == nil or type(record.Rarity) == "string", "Rarity must be a string")
		assert(record.MaxPlace == nil or type(record.MaxPlace) == "number" and record.MaxPlace > 0 and record.MaxPlace < math.huge and record.MaxPlace % 1 == 0, "MaxPlace must be a positive integer")
		assert(record.Variants == nil or type(record.Variants) == "table", "Variants must be an array")
		local unit = { UnitId = id, Name = text(record.Name, "Name"), ImageAssetId = image,
			Rarity = record.Rarity, MaxPlace = record.MaxPlace, Variants = {} }
		local seen = {}
		for _, variant in ipairs(record.Variants or {}) do
			assert(type(variant) == "table", "Variant must be a table")
			local variantId = text(variant.VariantId, "VariantId")
			assert(not seen[variantId], `Duplicate VariantId: {variantId}`)
			seen[variantId] = true
			local uri = Catalog.toImageUri(variant.ImageAssetId)
			if variant.ImageAssetId ~= nil and not uri then
				warn(`[MacUI Auto Play] {id}/{variantId}: invalid ImageAssetId; using base image`)
			end
			table.insert(unit.Variants, table.freeze({ VariantId = variantId,
				Name = text(variant.Name or variantId, "Variant name"), ImageAssetId = uri }))
		end
		table.freeze(unit.Variants)
		self.units[i], self.byId[id] = table.freeze(unit), unit
	end
	for key in records do
		assert(type(key) == "number" and key % 1 == 0 and key >= 1 and key <= #self.units, "UnitCatalog must be a dense array")
	end
	return self
end

function Catalog:Get(id)
	return self.byId[id]
end

function Catalog:Search(query)
	query = string.lower(query or "")
	local result = {}
	for _, unit in self.units do
		if string.find(string.lower(`{unit.Name} {unit.Rarity or ""} {unit.UnitId}`), query, 1, true) then
			table.insert(result, unit)
		end
	end
	return result
end

function Catalog:Image(id, variantId)
	local unit = self:Get(id)
	if not unit then return nil end
	for _, variant in unit.Variants do
		if variant.VariantId == variantId then return variant.ImageAssetId or unit.ImageAssetId end
	end
	return unit.ImageAssetId
end

return Catalog
