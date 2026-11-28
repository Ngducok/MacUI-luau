local Core = script.Parent.Parent.Core
local Theme = require(Core.Theme)
local Factory = require(Core.Factory)
local Animations = require(Core.Animations)
local Cleanup = require(Core.Cleanup)
local Control = require(script.Parent.Control)
local Button = require(script.Parent.Button)
local Display = require(script.Parent.Display)
local Icons = require(Core.Icons)

local UpdateLog = Control.extend("UpdateLog")
-- { label, colour token }. The label is written out, so the colour never carries the meaning alone.
local STATUS = {
	added = { "Added", "UpdateAdded" },
	fixed = { "Fixed", "UpdateFixed" },
	removed = { "Removed", "UpdateRemoved" },
}
-- Every type badge is as wide as the longest label, so entry text lines up in one column.
local MARKER_WIDTH = 60

export type Entry = { Id: number, Type: string, Text: string }
export type Options = {
	Id: string?, Title: string?, Version: string?, Date: string?,
	InitialVisibleCount: number?, Expandable: boolean?, LayoutOrder: number?,
}

local function optionalText(value, name)
	assert(value == nil or type(value) == "string", `{name} must be a string`)
end

function UpdateLog.new(ctx, parent, options: Options)
	options = table.clone(options or {})
	optionalText(options.Title, "Title")
	optionalText(options.Version, "Version")
	optionalText(options.Date, "Date")
	optionalText(options.Id, "Id")
	local limit = if options.InitialVisibleCount == nil then 5 else options.InitialVisibleCount
	assert(type(limit) == "number" and limit % 1 == 0 and limit >= 1 and limit < math.huge, "InitialVisibleCount must be a positive integer")
	assert(options.Expandable == nil or type(options.Expandable) == "boolean", "Expandable must be a boolean")
	local self = setmetatable(Control.new(ctx, parent, { LayoutOrder = options.LayoutOrder }, true), UpdateLog)
	self.options, self.limit = options, limit
	self.entries, self.rows, self.sequence = {}, {}, 0
	-- revealAll trails expanded while the list eases shut: the extra rows stay until they are clipped away.
	self.expanded, self.revealAll = false, false
	self.rowCleanup = self.cleanup:add(Cleanup.new())
	self.Instance.Name = options.Id or "UpdateLog"
	self.Instance:SetAttribute("NoWindowDrag", true)
	local gap = Theme.get("SpacingSmall")
	self.widget:FindFirstChildOfClass("UIListLayout").Padding = UDim.new(0, gap)
	local header = Factory.new("Frame", {
		Name = "Header", Size = UDim2.new(1, 0, 0, 28), BackgroundTransparency = 1,
		LayoutOrder = 1, Parent = self.widget,
	}, { Factory.list(gap, true) })
	self.titleLabel = Factory.text({
		Text = options.Title or "Update Logs", Typography = "Section", Size = UDim2.fromScale(0, 1),
		AutomaticSize = Enum.AutomaticSize.X, LayoutOrder = 1, Parent = header,
	}, { Factory.new("UIFlexItem", { FlexMode = Enum.UIFlexMode.Shrink }) })
	self.countBadge = Display.badge("0")
	self.countBadge.Name, self.countBadge.LayoutOrder, self.countBadge.Parent = "Count", 2, header
	self.countLabel = self.countBadge:FindFirstChild("Label")
	Factory.new("Frame", {
		Size = UDim2.fromScale(0, 1), BackgroundTransparency = 1, LayoutOrder = 3, Parent = header,
	}, { Factory.fill() })
	self.metadata = Factory.text({
		Name = "Metadata", Typography = "Hint", Size = UDim2.fromScale(0, 1),
		AutomaticSize = Enum.AutomaticSize.X, LayoutOrder = 4, Parent = header,
		Theme = { TextColor3 = "TextMuted" },
	}, { Factory.new("UISizeConstraint", { MaxSize = Vector2.new(150, math.huge) }) })
	self.expandButton, self.expandLabel = Button.make({ Text = "View all", Variant = "Ghost", LayoutOrder = 5 })
	self.expandButton.Name, self.expandButton.Selectable, self.expandButton.Parent = "ExpandUpdates", true, header
	-- Points right while collapsed and down while open, like a card's disclosure chevron.
	self.chevron = Icons.create({ Icon = "chevron-small-down", Color = "TextSecondary" }, 14, {
		Name = "Chevron", Rotation = -90, LayoutOrder = 3, Parent = self.expandButton,
	})
	self.cleanup:connect(self.expandButton.Activated, function()
		if not self.disabled then self:SetExpanded(not self.expanded) end
	end)
	Factory.new("Frame", {
		Name = "HeaderDivider", Size = UDim2.new(1, 0, 0, 1), BackgroundTransparency = 0.6,
		LayoutOrder = 2, Parent = self.widget, Theme = { BackgroundColor3 = "Border" },
	})
	self.list = Factory.new("Frame", {
		Name = "Entries", Size = UDim2.fromScale(1, 0), AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1, ClipsDescendants = true, LayoutOrder = 3, Parent = self.widget,
	})
	self.listLayout = Factory.list(0)
	self.listLayout.Parent = self.list
	self.cleanup:connect(self.listLayout:GetPropertyChangedSignal("AbsoluteContentSize"), function()
		if self.measured then self.measured(self.listLayout.AbsoluteContentSize.Y / self.ctx.scale()) end
	end)
	self.empty = Factory.text({
		Text = "No updates yet.", Typography = "Description", Size = UDim2.new(1, 0, 0, 34),
		Parent = self.list, Theme = { TextColor3 = "TextMuted" },
	})
	self:_refresh()
	return self
end

function UpdateLog:_showRows()
	for index, row in self.rows do
		row.Visible = self.revealAll or index <= self.limit
	end
end

function UpdateLog:_refresh()
	local count = #self.entries
	self:_showRows()
	self.empty.Visible = count == 0
	self.expandButton.Visible = self.options.Expandable ~= false and count > self.limit
	self.expandLabel.Text = if self.expanded then "Show less" else "View all"
	self.countLabel.Text = tostring(count)
	self.countBadge.Visible, self.countLabel.Visible = count > 0, count > 0
	local metadata = {}
	for _, key in { "Version", "Date" } do
		if self.options[key] and self.options[key] ~= "" then table.insert(metadata, self.options[key]) end
	end
	self.metadata.Text = table.concat(metadata, " · ")
	self.metadata.Visible = #metadata > 0
end

-- Eases the list to a height. `settle` runs when this ease finishes, unless a newer one replaced it.
function UpdateLog:_ease(height: number, settle: () -> ())
	local step = {}
	self.easeStep = step
	local function done()
		if self.easeStep == step then settle() end
	end
	local tween = Animations.tween(self.list, { Size = UDim2.new(1, 0, 0, height) }, Theme.Motion.Expand)
	if tween then
		tween.Completed:Once(done)
	else
		done()
	end
end

-- Entries wrap, so heights are measured rather than computed: the list eases between its laid-out heights
-- and goes back to sizing itself once it gets there.
function UpdateLog:_layoutList(animate: boolean)
	local list = self.list
	local token = {}
	self.layoutToken = token
	self.measured = nil
	local function settle()
		if self.layoutToken ~= token or self.destroyed then return end
		self.measured = nil
		self.revealAll = self.expanded
		self:_showRows()
		list.AutomaticSize = Enum.AutomaticSize.Y
		list.Size = UDim2.fromScale(1, 0)
	end
	-- With nothing beyond the preview there is no height to travel.
	if not animate or Animations.reducedMotion or #self.rows <= self.limit then
		settle()
		return
	end
	local scale = self.ctx.scale()
	list.AutomaticSize = Enum.AutomaticSize.None
	list.Size = UDim2.new(1, 0, 0, list.AbsoluteSize.Y / scale)
	if self.expanded then
		-- The rows being revealed have no height until the layout runs again, so the ease starts when it reports them.
		local started = false
		self.revealAll = true
		self.measured = function(height)
			started = true
			self:_ease(height, settle)
		end
		task.delay(Theme.Motion.Expand, function()
			if not started then settle() end
		end)
	else
		-- Closing ends flush with the last previewed row; the rows below it are hidden once they are clipped away.
		local last = self.rows[self.limit]
		self:_ease((last.AbsolutePosition.Y + last.AbsoluteSize.Y - list.AbsolutePosition.Y) / scale, settle)
	end
end

function UpdateLog:_row(parent, entry, cleanup)
	local status = STATUS[entry.Type]
	-- Rows are information, not actions: no hover state, and they grow to show the whole entry.
	local row = cleanup:add(Factory.new("Frame", {
		Name = `Entry{entry.Id}`, Size = UDim2.fromScale(1, 0), AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1, LayoutOrder = entry.Id, Parent = parent,
	}, { Factory.padding(7, 0) }))
	row:SetAttribute("EntryId", entry.Id)
	row:SetAttribute("Status", status[1])
	local marker = Factory.new("Frame", {
		Name = "Marker", Size = UDim2.fromOffset(MARKER_WIDTH, 20), BackgroundTransparency = 0.84,
		Parent = row, Theme = { BackgroundColor3 = status[2] },
	}, { Factory.corner("SM") })
	Factory.text({
		Name = "Symbol", Text = status[1], Typography = "Hint", Size = UDim2.fromScale(1, 1),
		TextXAlignment = Enum.TextXAlignment.Center, TextTruncate = Enum.TextTruncate.None, Parent = marker,
		Theme = { TextColor3 = status[2] },
	})
	Factory.text({
		Name = "Description", Text = entry.Text, Typography = "Control",
		Position = UDim2.fromOffset(MARKER_WIDTH + 10, 0), Size = UDim2.new(1, -MARKER_WIDTH - 10, 0, 20),
		AutomaticSize = Enum.AutomaticSize.Y, TextWrapped = true, RichText = false,
		TextTruncate = Enum.TextTruncate.None, Parent = row, Theme = { TextColor3 = "UpdateText" },
	})
	return row
end

function UpdateLog:AddEntry(kind: string, text: string): number
	assert(not self.destroyed, "UpdateLog is destroyed")
	assert(STATUS[kind], "Entry type must be added, fixed or removed")
	assert(type(text) == "string" and string.find(text, "%S"), "Entry text must be a non-empty string")
	self.sequence += 1
	local entry = { Id = self.sequence, Type = kind, Text = text }
	table.insert(self.entries, entry)
	table.insert(self.rows, self:_row(self.list, entry, self.rowCleanup))
	self:_refresh()
	if self.disabled then Control.SetDisabled(self, true) end
	return self.sequence
end

function UpdateLog:GetWriters()
	return function(text) return self:AddEntry("added", text) end,
		function(text) return self:AddEntry("fixed", text) end,
		function(text) return self:AddEntry("removed", text) end
end

function UpdateLog:GetEntries(): { Entry }
	local result = {}
	for _, entry in self.entries do table.insert(result, table.clone(entry)) end
	return result
end

function UpdateLog:Clear()
	assert(not self.destroyed, "UpdateLog is destroyed")
	self.expanded = false
	Animations.tween(self.chevron, { Rotation = -90 })
	self.rowCleanup:clean()
	table.clear(self.entries)
	table.clear(self.rows)
	self:_layoutList(false)
	self:_refresh()
end

function UpdateLog:SetVersion(version: string?)
	assert(not self.destroyed, "UpdateLog is destroyed")
	optionalText(version, "Version")
	self.options.Version = version
	self:_refresh()
end

function UpdateLog:SetExpanded(expanded: boolean)
	assert(not self.destroyed, "UpdateLog is destroyed")
	assert(type(expanded) == "boolean", "Expanded must be a boolean")
	if expanded and self.disabled then return end
	if self.expanded ~= expanded then
		self.expanded = expanded
		Animations.tween(self.chevron, { Rotation = if expanded then 0 else -90 }, Theme.Motion.Expand)
		self:_layoutList(true)
	end
	self:_refresh()
end

function UpdateLog:IsExpanded(): boolean
	return self.expanded
end

function UpdateLog:SetDisabled(disabled: boolean)
	Control.SetDisabled(self, disabled)
	-- The button fades through its own disabled look instead of only greying its label.
	self.expandButton.Interactable = not disabled
end

function UpdateLog:SetTitle(title: string)
	assert(type(title) == "string", "Title must be a string")
	Control.SetTitle(self, title)
	self:_refresh()
end

return UpdateLog
