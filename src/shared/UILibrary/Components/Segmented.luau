local Control = require(script.Parent.Control)
local Primitives = require(script.Parent.Primitives)

-- Two to five short, mutually exclusive choices, all visible at once (a Dropdown hides them behind a click).
local Segmented = Control.extend("Segmented")
Segmented.dimsWhenDisabled = true

local HEIGHT = 28
-- Default width per segment; fits about eight characters. Width overrides the whole control.
local SEGMENT = 72

-- Options: { "A", "B" } or { { Value = any, Label = string?, Icon = string? } }.
local function entries(options: { any }): { { Id: any, Label: string, Icon: string? } }
	local list = {}
	for _, item in options do
		local value = if type(item) == "table" then item.Value else item
		assert(value ~= nil, "Segmented options need a Value")
		local label = if type(item) == "table" and item.Label ~= nil then item.Label else tostring(value)
		table.insert(list, { Id = value, Label = label, Icon = if type(item) == "table" then item.Icon else nil })
	end
	return list
end

function Segmented.new(ctx, parent, options)
	local items = entries(options.Options or {})
	assert(#items >= 2 and #items <= 5, "Segmented needs two to five Options")
	assert(options.Width == nil or (type(options.Width) == "number" and options.Width > 0), "Width must be a positive number")
	local self = setmetatable(Control.new(ctx, parent, options), Segmented)
	self.items = items

	-- The flag is read first so the selection starts where it belongs instead of gliding there on creation.
	local choices
	self:bind(self:normalize(options.Default), function(value)
		if choices then
			choices.Set(value, true)
		end
	end)
	choices = Primitives.segmented({
		Name = "Choices",
		Options = items,
		Value = self:GetValue(),
		Height = HEIGHT,
		OnChanged = function(value)
			self:SetValue(value)
		end,
	})
	choices.Instance.Size = UDim2.fromOffset(options.Width or #items * SEGMENT, HEIGHT)
	choices.Instance.LayoutOrder = 1
	choices.Instance.Parent = self.widget
	self.choices = choices

	local labels = {}
	for _, item in items do
		table.insert(labels, item.Label)
	end
	self:register(`segmented choice option {table.concat(labels, " ")}`)
	return self
end

function Segmented:normalize(value)
	for _, item in self.items do
		if item.Id == value then
			return value
		end
	end
	return self.items[1].Id
end

function Segmented:stateText(): string?
	local value = self:GetValue()
	for _, item in self.items do
		if item.Id == value then
			return item.Label
		end
	end
	return nil
end

return Segmented
