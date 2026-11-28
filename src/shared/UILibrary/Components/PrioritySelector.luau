local Core = script.Parent.Parent.Core
local Theme = require(Core.Theme)
local Factory = require(Core.Factory)
local Animations = require(Core.Animations)
local Cleanup = require(Core.Cleanup)
local Icons = require(Core.Icons)
local Input = require(Core.Input)
local Interact = require(Core.Interact)
local Util = require(Core.Util)
local Control = require(script.Parent.Control)
local PopupManager = require(script.Parent.Parent.Overlays.PopupManager)
local GuiService = game:GetService("GuiService")

local PrioritySelector = Control.extend("PrioritySelector")

-- Shown under the title when the caller gives no description: nothing else says that position means priority.
local HINT = "Highest priority first. Select an item to move it."
-- The position picker lists one row per rank, and scrolls past MAX_ROWS of them.
local PICKER_WIDTH, ROW, ROW_GAP, MAX_ROWS = 240, 30, 4, 8
-- Fills get lighter as the pointer engages them. A picker row starts one step up when it is the current rank.
local RAMP = { "SurfaceHover", "SurfaceActive", "ControlHover", "ControlPress" }
-- Rank beads: a faint tint of the text colour, so they read lighter on dark fills and darker on light ones.
local BEAD, BEAD_TINT, BEAD_ACCENT = 20, 0.9, 0.82

-- A round bead holding a rank number; it widens into a pill when the ranks need two digits.
local function rankBead(parent: Instance, count: number, x: number)
	local width = math.max(BEAD, #tostring(count) * 7 + 10)
	local bead = Factory.new("Frame", {
		Name = "RankBadge", Size = UDim2.fromOffset(width, BEAD), BackgroundTransparency = BEAD_TINT,
		AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, x, 0.5, 0), Parent = parent,
		Theme = { BackgroundColor3 = "TextPrimary" },
	}, { Factory.round() })
	local label = Factory.text({
		Name = "Rank", Size = UDim2.fromScale(1, 1), Typography = "SectionHeader", Parent = bead,
		TextXAlignment = Enum.TextXAlignment.Center, TextTruncate = Enum.TextTruncate.None,
		Theme = { TextColor3 = "TextSecondary" },
	})
	return bead, label, width
end

-- Accent marks the item being moved (its chip, and its current row in the picker).
local function paintBead(bead: Frame, label: TextLabel, accent: boolean, duration: number?)
	Interact.recolor(bead, { BackgroundColor3 = if accent then "Accent" else "TextPrimary" }, duration)
	Animations.tween(bead, { BackgroundTransparency = if accent then BEAD_ACCENT else BEAD_TINT }, duration)
	Interact.recolor(label, { TextColor3 = if accent then "Accent" else "TextSecondary" }, duration)
end

export type Item = { Id: string, Label: string }
export type Options = {
	Id: string?, Title: string?, Description: string?, Items: { Item | string },
	Default: { string }?, Columns: ("Auto" | number)?,
	OnChanged: (({ string }) -> ())?, Callback: (({ string }) -> ())?,
	LayoutOrder: number?, Searchable: boolean?, Keywords: string?, Aliases: (string | { string })?,
}

local function same(a, b)
	if #a ~= #b then return false end
	for i, id in a do if b[i] ~= id then return false end end
	return true
end

local function array(value)
	assert(type(value) == "table", "Expected an array")
	for key in value do
		assert(type(key) == "number" and key % 1 == 0 and key >= 1 and key <= #value, "Expected a dense array")
	end
	for i = 1, #value do assert(value[i] ~= nil, "Expected a dense array") end
end

local function itemsOf(items)
	array(items)
	local list, byId = {}, {}
	for _, item in items do
		local id = if type(item) == "string" then item else type(item) == "table" and item.Id
		local label = if type(item) == "string" then item else type(item) == "table" and item.Label
		assert(type(id) == "string" and id ~= "" and type(label) == "string", "Items need a non-empty Id and string Label")
		assert(not byId[id], `Duplicate item id "{id}"`)
		local entry = { Id = id, Label = label }
		byId[id] = entry
		table.insert(list, entry)
	end
	return list, byId
end

function PrioritySelector:_reconcile(order, strict)
	if strict then array(order) end
	local result, seen = {}, {}
	for _, id in if type(order) == "table" then order else {} do
		local valid = type(id) == "string" and self.byId[id] ~= nil and not seen[id]
		assert(not strict or valid, `Unknown or duplicate item id "{tostring(id)}"`)
		if valid then seen[id] = true; table.insert(result, id) end
	end
	for _, item in self.items do
		if not seen[item.Id] then table.insert(result, item.Id) end
	end
	return result
end

function PrioritySelector.new(ctx, parent, options: Options)
	options = table.clone(options or {})
	assert(options.Columns == nil or options.Columns == "Auto" or options.Columns == 1 or options.Columns == 2 or options.Columns == 3, "Columns must be Auto, 1, 2 or 3")
	options.Columns = options.Columns or 2
	for _, key in { "Callback", "OnChanged" } do
		assert(options[key] == nil or type(options[key]) == "function", `{key} must be a function`)
	end
	local items, byId = itemsOf(if options.Items == nil then {} else options.Items)
	local default = PrioritySelector._reconcile({ items = items, byId = byId }, if options.Default == nil then {} else options.Default, true)
	assert(options.Id == nil or (type(options.Id) == "string" and options.Id ~= ""), "Id must be a non-empty string")
	assert(not (ctx.store.defined and ctx.store.defined[options.Id]), "PrioritySelector Id already exists in this window")
	local self = setmetatable(Control.new(ctx, parent, options, true), PrioritySelector)
	self.items, self.byId, self.order = items, byId, {}
	self.itemCleanup = self.cleanup:add(Cleanup.new())
	self.pickerCleanup = self.cleanup:add(Cleanup.new())
	self.cleanup:add(function() if self.stopGesture then self.stopGesture() end end)
	self.Instance:SetAttribute("NoWindowDrag", true)
	self.widget:FindFirstChildOfClass("UIListLayout").HorizontalAlignment = Enum.HorizontalAlignment.Left
	if self.titleLabel then
		self.titleLabel.FontFace = Theme.Typography.Section.FontFace
		self.titleLabel.TextSize = Theme.Typography.Section.TextSize
	end
	if options.Title ~= nil and options.Description == nil then
		self.descriptionLabel.Text, self.descriptionLabel.Visible = HINT, true
	end
	self.grid = Factory.new("Frame", {
		Name = "RankChips", Size = UDim2.new(1, 0, 0, 0), BackgroundTransparency = 1,
		LayoutOrder = 1, Parent = self.widget,
	})
	self.gridLayout = Factory.new("UIGridLayout", {
		CellSize = UDim2.fromOffset(180, 38), CellPadding = UDim2.fromOffset(Theme.get("SpacingSmall"), Theme.get("SpacingSmall")),
		SortOrder = Enum.SortOrder.LayoutOrder, Parent = self.grid,
	})
	self.gridLayout.FillDirectionMaxCells = if type(options.Columns) == "number" then options.Columns else 2
	self.cleanup:connect(self.grid:GetPropertyChangedSignal("AbsoluteSize"), function() self:_fit() end)
	local id, loaded = ctx.store:define(options.Id, default, function(value) return self:_reconcile(value, false) end)
	self.id, self.order = id, table.clone(loaded)
	self.cleanup:add(function() ctx.store:remove(id) end)
	self.cleanup:add(ctx.store:observe(id, function(value)
		if same(value, self.order) then return end
		local before = self.order
		self.order = table.clone(value)
		self:_render()
		self:_flashMove(before)
		if not self.silent then Util.safeCall(options.OnChanged or options.Callback, self:GetOrder()) end
	end))
	self:_buildItems()
	self:register("priority order rank")
	return self
end

function PrioritySelector:_dismiss(restoreFocus)
	if self.destroyed then return end
	self.restoreFocus = restoreFocus
	if self.popup then self.popup.close() end
end

function PrioritySelector:_select(itemId)
	if self.selectedItemId == itemId then self:_dismiss(true); return end
	self:_dismiss(false)
	self.selectedItemId = itemId
	self:_buildPicker()
	self:_render(Theme.Motion.Select)
	self.restoreFocus = nil
	self.popup = self.ctx.popups:open({
		content = self.panel, anchor = self.chips[itemId].button, regions = { self.Instance },
		onClose = function()
			local focused = GuiService.SelectedObject
			local hadFocus = focused and (focused:IsDescendantOf(self.panel) or focused:IsDescendantOf(self.Instance))
			local restore = self.restoreFocus ~= false and hadFocus
			self.popup, self.selectedItemId = nil, nil
			self.panel, self.positions, self.positionLayout = nil, nil, nil
			self.positionButtons, self.panelTitle, self.dismissButton = nil, nil, nil
			self.pickerCleanup:clean()
			if self.stopGesture then self.stopGesture() end
			self.gestureScrolls = nil
			self:_render(Theme.Motion.Select)
			if restore and self.chips[itemId] and self.chips[itemId].button.Parent then
				GuiService.SelectedObject = self.chips[itemId].button
			end
		end,
	})
	self.pickerCleanup:connect(self.popup.uiScale:GetPropertyChangedSignal("Scale"), function() self:_fitPicker() end)
end

function PrioritySelector:_trackPress(button, cleanup)
	(cleanup or self.itemCleanup):connect(button.InputBegan, function(input)
		if self.disabled or not Input.isPointer(input) then return end
		if self.stopGesture then self.stopGesture() end
		self.gestureBlocked = false
		self.gestureScrolls = {}
		local ancestor = button.Parent
		while ancestor do
			if ancestor:IsA("ScrollingFrame") then
				table.insert(self.gestureScrolls, { frame = ancestor, position = ancestor.CanvasPosition })
			end
			ancestor = ancestor.Parent
		end
		local origin = Input.position(input)
		self.stopGesture = Input.drag(input, function(point)
			if (point - origin).Magnitude >= 8 then self.gestureBlocked = true end
		end, function() self.stopGesture = nil end)
	end)
end

function PrioritySelector:_canActivate(input)
	if self.disabled then return false end
	if input and Input.isPointer(input) then
		if self.gestureBlocked then return false end
		for _, scroll in self.gestureScrolls or {} do
			if not scroll.frame.Parent or scroll.frame.CanvasPosition ~= scroll.position then return false end
		end
	end
	return true
end

function PrioritySelector:_buildPicker()
	local padding, gap = Theme.get("SpacingMedium"), Theme.get("SpacingSmall")
	self.panel = PopupManager.surface(PICKER_WIDTH, { Name = "PriorityPositionPicker" })
	self.panel:SetAttribute("ItemId", self.selectedItemId)
	self.panel:SetAttribute("NoWindowDrag", true)
	Factory.padding(padding).Parent = self.panel
	Factory.list(gap).Parent = self.panel
	local header = Factory.new("Frame", {
		Name = "Header", Size = UDim2.new(1, 0, 0, 28), BackgroundTransparency = 1,
		LayoutOrder = 1, Parent = self.panel,
	})
	self.panelTitle = Factory.text({
		Text = `Move {self.byId[self.selectedItemId].Label} to…`, Typography = "Section",
		Size = UDim2.new(1, -34, 1, 0), Parent = header,
	})
	self.dismissButton = Factory.button({
		Name = "DismissPositionPicker", Size = UDim2.fromOffset(28, 28), Selectable = true,
		AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.fromScale(1, 0.5), Parent = header,
		Theme = { BackgroundColor3 = "SurfaceHover" },
	}, { Factory.corner("SM") })
	Icons.create({ Icon = "x", Color = "TextSecondary" }, 14, {
		AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Parent = self.dismissButton,
	})
	Interact.fill(self.dismissButton, Interact.Looks.Quiet, self.pickerCleanup)
	self:_trackPress(self.dismissButton, self.pickerCleanup)
	self.pickerCleanup:connect(self.dismissButton.Activated, function(input)
		if self:_canActivate(input) then self:_dismiss(true) end
	end)
	self.positions = Factory.new("ScrollingFrame", {
		Name = "Positions", Size = UDim2.new(1, 0, 0, 0), BackgroundTransparency = 1,
		CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y,
		ScrollBarThickness = 3, ScrollingDirection = Enum.ScrollingDirection.Y,
		ClipsDescendants = true, LayoutOrder = 2, Parent = self.panel,
		Theme = { ScrollBarImageColor3 = "TextMuted" },
	})
	-- One row per rank, each naming the item that holds it now, so the result of a move is clear before it is made.
	self.positionLayout = Factory.new("UIGridLayout", {
		CellSize = UDim2.fromOffset(PICKER_WIDTH - padding * 2, ROW), CellPadding = UDim2.fromOffset(0, ROW_GAP),
		FillDirectionMaxCells = 1, SortOrder = Enum.SortOrder.LayoutOrder, Parent = self.positions,
	})
	self.positionButtons = {}
	for index = 1, #self.order do
		local position = Factory.button({
			Name = `Position{index}`, LayoutOrder = index, Selectable = true, Parent = self.positions,
			BackgroundTransparency = 0, Theme = { BackgroundColor3 = RAMP[1] },
		}, { Factory.corner("SM") })
		local bead, label, rankWidth = rankBead(position, #self.order, 6)
		label.Text = tostring(index)
		local occupant = Factory.text({
			Name = "Occupant", Position = UDim2.fromOffset(rankWidth + 14, 0),
			Size = UDim2.new(1, -rankWidth - 22, 1, 0), Parent = position, Theme = { TextColor3 = "TextSecondary" },
		})
		self:_trackPress(position, self.pickerCleanup)
		self.pickerCleanup:connect(position.Activated, function(input)
			if self:_canActivate(input) and self.selectedItemId then
				self:Move(self.selectedItemId, index)
				self:_dismiss(true)
			end
		end)
		self.pickerCleanup:connect(position:GetPropertyChangedSignal("GuiState"), function()
			self:_paintPosition(index, Interact.duration(Interact.state(position)))
		end)
		self.positionButtons[index] = { button = position, bead = bead, label = label, occupant = occupant }
	end
	self.pickerCleanup:connect(self.ctx.popups.layer:GetPropertyChangedSignal("AbsoluteSize"), function() self:_fitPicker() end)
	self:_fitPicker()
end

function PrioritySelector:_fitPicker()
	if not self.panel then return end
	local padding, gap = Theme.get("SpacingMedium"), Theme.get("SpacingSmall")
	local count, scale = #self.order, self.ctx.popups.scale
	local bounds = self.ctx.popups.layer.AbsoluteSize
	local width = math.max(1, math.floor(math.min(PICKER_WIDTH, (bounds.X - 16) / scale)))
	local shown = math.min(count, MAX_ROWS)
	local available = math.max(0, (bounds.Y - 16) / scale - padding * 2 - 28 - gap)
	local height = math.min(shown * ROW + math.max(0, shown - 1) * ROW_GAP, available)
	self.positions.ScrollingEnabled = height < count * ROW + math.max(0, count - 1) * ROW_GAP
	local reserve = if self.positions.ScrollingEnabled then 6 else 0
	self.panel.Size = UDim2.fromOffset(width, 0)
	self.positionLayout.CellSize = UDim2.fromOffset(math.max(1, width - padding * 2 - reserve), ROW)
	self.positions.Size = UDim2.new(1, 0, 0, math.floor(height))
end

function PrioritySelector:_fit()
	local width = math.floor(self.grid.AbsoluteSize.X / self.ctx.scale() + 0.001)
	if width > 0 then
		local columns = if width >= 590 then 3 elseif width >= 370 then 2 else 1
		if self.columns == 3 and width >= 588 then columns = 3
		elseif self.columns == 2 and width >= 368 and width < 590 then columns = 2 end
		if type(self.options.Columns) == "number" then columns = math.min(columns, self.options.Columns) end
		self.columns = columns
		self.gridLayout.FillDirectionMaxCells = columns
		local gap = Theme.get("SpacingSmall")
		local cell = math.max(1, math.floor((width - gap * (columns - 1)) / columns))
		if self.cell ~= cell then self.cell = cell; self.gridLayout.CellSize = UDim2.fromOffset(cell, 38) end
	end
	self:_syncHeight()
	if self.panel then self:_fitPicker() end
end

-- Height derives from the item count and columns (rows * 38 + gaps) so it is exact
-- even when the card is collapsed (width 0) or during a UIScale tween.
function PrioritySelector:_syncHeight()
	local columns = math.max(1, self.columns or (if type(self.options.Columns) == "number" then self.options.Columns else 2))
	local rows = math.ceil(#self.items / columns)
	self.grid.Size = UDim2.new(1, 0, 0, rows * 38 + math.max(0, rows - 1) * Theme.get("SpacingSmall"))
end

function PrioritySelector:_buildItems()
	self.itemCleanup:clean()
	self.chips = {}
	for _, item in self.items do
		local chip = self.itemCleanup:add(Factory.button({
			Name = item.Id, Selectable = true, Parent = self.grid,
			BackgroundTransparency = 0, Theme = { BackgroundColor3 = RAMP[2] },
		}, { Factory.corner("MD"), Factory.padding(0, Theme.get("SpacingMedium")) }))
		-- Opaque, and states only change its colour: a translucent stroke doubles up at the rounded corners.
		local border = Factory.stroke("Border")
		border.Parent = chip
		-- The rank bead tints whatever fill the chip has, so it stays legible on every state of it.
		local badge, rank, rankWidth = rankBead(chip, #self.items, 0)
		Factory.text({
			Text = item.Label, Typography = "Control", Position = UDim2.fromOffset(rankWidth + 10, 0),
			Size = UDim2.new(1, -rankWidth - 30, 1, 0), Parent = chip,
		})
		-- Up and down together read as "reorder", where a single down chevron read as a plain dropdown.
		local chevron = Factory.new("Frame", {
			Name = "Reorder", Size = UDim2.fromOffset(12, 18), BackgroundTransparency = 1,
			AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.fromScale(1, 0.5), Parent = chip,
		})
		local arrows = {}
		for half, icon in { "chevron-small-up", "chevron-small-down" } do
			arrows[half] = Icons.create({ Icon = icon, Color = "TextMuted" }, 12, {
				AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, 0, 0.5, if half == 1 then -3 else 3),
				Parent = chevron,
			})
		end
		self:_trackPress(chip)
		self.itemCleanup:connect(chip.Activated, function(input)
			if self:_canActivate(input) then self:_select(item.Id) end
		end)
		self.itemCleanup:connect(chip:GetPropertyChangedSignal("GuiState"), function()
			self:_paintChip(item.Id, Interact.duration(Interact.state(chip)))
		end)
		self.chips[item.Id] = { button = chip, badge = badge, rank = rank, border = border, chevron = chevron, arrows = arrows }
	end
	self:_fit()
	self:_render()
	if self.disabled then Control.SetDisabled(self, true) end
end

-- Idle, hover and press each get their own fill; the chip whose picker is open wears an accent outline.
function PrioritySelector:_paintChip(id, duration)
	local chip = self.chips[id]
	local open = id == self.selectedItemId
	local state = chip.button.GuiState
	local level = 2
	if not self.disabled then
		if state == Enum.GuiState.Press then level = 4
		elseif state == Enum.GuiState.Hover then level = 3 end
	end
	Interact.recolor(chip.button, { BackgroundColor3 = RAMP[level] }, duration)
	Animations.tween(chip.button, {
		BackgroundTransparency = if self.disabled then Interact.Looks.Control.Disabled[2] else 0,
	}, duration)
	Interact.recolor(chip.border, { Color = if open then "Accent" else "Border" }, duration)
	paintBead(chip.badge, chip.rank, open, duration)
	local tone = if open then "Accent" else "TextMuted"
	for _, arrow in chip.arrows do
		Interact.recolor(arrow, { TextColor3 = tone }, duration)
	end
end

function PrioritySelector:_paintPosition(index, duration)
	local position = self.positionButtons[index]
	local current = self.selectedItemId ~= nil and self.order[index] == self.selectedItemId
	local state = position.button.GuiState
	local level = if current then 2 else 1
	if not self.disabled then
		if state == Enum.GuiState.Press then level += 2
		elseif state == Enum.GuiState.Hover then level += 1 end
	end
	local occupant = self.byId[self.order[index]]
	position.occupant.Text = if occupant then occupant.Label else ""
	Interact.recolor(position.button, { BackgroundColor3 = RAMP[level] }, duration)
	paintBead(position.bead, position.label, current, duration)
	Interact.recolor(position.occupant, { TextColor3 = if current then "TextPrimary" else "TextSecondary" }, duration)
end

-- A reorder is instant in the grid, so the chip that moved and the chip it displaced light up and ease back.
function PrioritySelector:_flashMove(before)
	if Animations.reducedMotion then return end
	local was = {}
	for index, id in before do was[id] = index end
	local mover, distance = nil, 0
	for index, id in self.order do
		local delta = math.abs(index - (was[id] or index))
		if delta > distance then mover, distance = id, delta end
	end
	if not mover then return end
	local displaced = before[table.find(self.order, mover)]
	-- Deferred so the picker's own dismissal, which repaints every chip, cannot cut the flash short.
	task.defer(function()
		if self.destroyed or self.disabled then return end
		self:_flash(mover, true)
		if displaced ~= mover then self:_flash(displaced, false) end
	end)
end

function PrioritySelector:_flash(id, strong)
	local chip = id and self.chips[id]
	if not chip then return end
	Theme.bind(chip.button, { BackgroundColor3 = RAMP[if strong then 4 else 3] })
	Theme.bind(chip.border, { Color = "Accent" })
	if strong then
		Theme.bind(chip.rank, { TextColor3 = "Accent" })
		Theme.bind(chip.badge, { BackgroundColor3 = "Accent" })
		chip.badge.BackgroundTransparency = BEAD_ACCENT
	end
	self:_paintChip(id, Theme.Motion.Reorder)
end

function PrioritySelector:_render(duration)
	self:_fit()
	for index, id in self.order do
		local chip = self.chips and self.chips[id]
		if chip then
			chip.button.LayoutOrder = index
			chip.rank.Text = tostring(index)
			self:_paintChip(id, duration)
		end
	end
	for index in self.positionButtons or {} do self:_paintPosition(index, duration) end
end

function PrioritySelector:GetOrder(): { string }
	return table.clone(self.order)
end

function PrioritySelector:SetOrder(order: { string }, options: { Silent: boolean }?)
	assert(options == nil or (type(options) == "table" and (options.Silent == nil or type(options.Silent) == "boolean")), "SetOrder options need a boolean Silent")
	local nextOrder = self:_reconcile(order, true)
	if same(nextOrder, self.order) then return end
	self.silent = options and options.Silent == true
	self.ctx.store:set(self.id, nextOrder)
	self.silent = false
end

function PrioritySelector:Move(itemId: string, targetIndex: number)
	assert(self.byId[itemId], "Unknown item Id")
	assert(type(targetIndex) == "number" and targetIndex % 1 == 0 and targetIndex >= 1 and targetIndex <= #self.order, "Target position is out of range")
	local order = self:GetOrder()
	local from = table.find(order, itemId)
	if from == targetIndex then return end
	table.remove(order, from)
	table.insert(order, targetIndex, itemId)
	self:SetOrder(order)
end

function PrioritySelector:SetItems(items: { Item | string })
	local list, byId = itemsOf(items)
	local selected = self.selectedItemId
	self:_dismiss(false)
	self.items, self.byId = list, byId
	local order = self:_reconcile(self.order, false)
	self:_buildItems()
	self:SetOrder(order)
	if selected and byId[selected] and not self.destroyed then self:_select(selected) end
end

function PrioritySelector:SetVisible(visible)
	if not visible then self:_dismiss(false) end
	Control.SetVisible(self, visible)
end

function PrioritySelector:SetDisabled(disabled)
	if disabled then self:_dismiss(false) end
	Control.SetDisabled(self, disabled)
	self:_render()
end

function PrioritySelector:Destroy()
	if self.destroyed then return end
	self:_dismiss(false)
	Control.Destroy(self)
end

function PrioritySelector:stateText(): string
	local labels = {}
	for _, id in self.order do if self.byId[id] then table.insert(labels, self.byId[id].Label) end end
	return table.concat(labels, ", ")
end

PrioritySelector.GetValue = PrioritySelector.GetOrder
PrioritySelector.SetValue = PrioritySelector.SetOrder

return PrioritySelector
