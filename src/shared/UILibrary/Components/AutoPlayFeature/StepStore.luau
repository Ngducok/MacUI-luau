local Steps = {}
Steps.__index = Steps

local function text(value, name)
	assert(type(value) == "string" and value:match("%S"), `{name} must be a non-empty string`)
	return value
end

local function number(value, name, minimum, integer)
	assert(type(value) == "number" and value >= minimum and value < math.huge and (not integer or value % 1 == 0), `{name} is invalid`)
	return value
end

local function normalize(step)
	assert(type(step) == "table", "Step must be a table")
	assert(step.Action == "Place" or step.Action == "Upgrade", "Action must be Place or Upgrade")
	assert(step.Enabled == nil or type(step.Enabled) == "boolean", "Enabled must be a boolean")
	local result = { StepId = text(step.StepId, "StepId"), UnitId = text(step.UnitId, "UnitId"),
		Action = step.Action, Enabled = step.Enabled ~= false,
		Delay = number(step.Delay or 0, "Delay", 0, false) }
	if step.Action == "Place" then result.Count = number(step.Count or 1, "Count", 1, true)
	else result.TargetLevel = number(step.TargetLevel or 1, "TargetLevel", 1, true) end
	for _, key in { "VariantId", "Condition", "TargetSlot" } do
		if step[key] ~= nil and step[key] ~= "" then result[key] = text(step[key], key) end
	end
	return result
end

function Steps.normalize(records)
	assert(type(records) == "table", "Steps must be an array")
	local result, seen = {}, {}
	for _, step in ipairs(records) do
		local copy = normalize(step)
		assert(not seen[copy.StepId], `Duplicate StepId: {copy.StepId}`)
		seen[copy.StepId] = true
		table.insert(result, copy)
	end
	for key in records do
		assert(type(key) == "number" and key % 1 == 0 and key >= 1 and key <= #result, "Steps must be a dense array")
	end
	return result
end

function Steps.new(records)
	local self = setmetatable({ sequence = 0, used = {} }, Steps)
	self:SetSteps(records or {})
	return self
end

function Steps:GetSteps()
	local result = {}
	for _, step in self.records do table.insert(result, table.clone(step)) end
	return result
end

function Steps:Find(id)
	for i, step in self.records do
		if step.StepId == id then return table.clone(step), i end
	end
	return nil
end

function Steps:SetSteps(records)
	self.records = Steps.normalize(records)
	for _, step in self.records do self.used[step.StepId] = true end
	self.removed = nil
end

function Steps:Add(fields)
	assert(type(fields) == "table", "Step fields must be a table")
	local step = table.clone(fields)
	local id
	repeat self.sequence += 1; id = `step_{self.sequence}` until not self.used[id]
	step.StepId = id
	step = normalize(step)
	self.used[id] = true
	table.insert(self.records, step)
	return id
end

function Steps:Update(id, fields)
	local step, index = self:Find(id)
	assert(step, `Unknown StepId: {id}`)
	assert(type(fields) == "table", "Step fields must be a table")
	for key, value in fields do step[key] = value end
	step.StepId = id
	self.records[index] = normalize(step)
end

function Steps:Move(id, target)
	local step, index = self:Find(id)
	assert(step, `Unknown StepId: {id}`)
	number(target, "Target position", 1, true)
	assert(target <= #self.records, "Target position is outside queue")
	table.remove(self.records, index)
	table.insert(self.records, target, step)
end

function Steps:Remove(id)
	local step, index = self:Find(id)
	assert(step, `Unknown StepId: {id}`)
	table.remove(self.records, index)
	self.removed = { step = step, index = index }
end

function Steps:Undo()
	local removed = self.removed
	if not removed or self:Find(removed.step.StepId) then return false end
	table.insert(self.records, math.min(removed.index, #self.records + 1), removed.step)
	self.removed = nil
	return true
end

function Steps.normalizeState(value)
	assert(type(value) == "table" and type(value.Presets) == "table", "Auto Play state needs Steps and Presets")
	local result = { Steps = Steps.normalize(value.Steps), Presets = {} }
	for name, records in value.Presets do result.Presets[text(name, "Preset name")] = Steps.normalize(records) end
	return result
end

return Steps
