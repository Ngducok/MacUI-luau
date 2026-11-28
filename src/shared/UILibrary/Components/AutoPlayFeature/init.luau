local Components = script.Parent
local Core = Components.Parent.Core
local Factory = require(Core.Factory)
local Theme = require(Core.Theme)
local Icons = require(Core.Icons)
local Animations = require(Core.Animations)
local Interact = require(Core.Interact)
local Cleanup = require(Core.Cleanup)
local Store = require(Core.Store)
local Util = require(Core.Util)
local PopupManager = require(Components.Parent.Overlays.PopupManager)
local Control = require(Components.Control)
local Dropdown = require(Components.Dropdown)
local Button = require(Components.Button)
local Display = require(Components.Display)
local Primitives = require(Components.Primitives)
local Catalog = require(script.UnitCatalogStore)
local Steps = require(script.StepStore)
local UserInputService = game:GetService("UserInputService")

local AutoPlay = Control.extend("AutoPlay")

local PAD = 12
local GAP = 12
local HEAD = 24
local LINE = 28
local ROW_GAP = 6
local TOOLBAR = 30
local NOTICE = 20
local UNIT_ROW = 40
local STEP_ROW = 48
local STEPPER = 88
local OPTIONS = LINE * 2 + ROW_GAP
local LIST_TOP = PAD + HEAD + 8 + LINE + 8
local QUEUE_TOP = PAD + HEAD + 6
local HINT = 44
-- Around the composer's fields: top padding, then the gap, pinned Add row and bottom padding under them.
local DOCK_CHROME = PAD + 8 + LINE + PAD
-- The composer's field scroller is this much larger than its content, so focus outlines are not clipped,
-- and reaches this far into the pane's right padding, so its scroll bar stays off the fields.
local INSET = 2
local GUTTER = 6
-- The composer never takes the unit list below three rows.
local LIST_MIN = 3 * (UNIT_ROW + 2)
local EMPTY = 112
-- Queue row: where its text starts, and what the ↑ ↓ ⋯ cluster keeps free on the right.
local TEXT_X = 76
local ROW_RESERVE = 94
-- Tall enough for three unit rows above a composer with a variant picker.
local MIN_PANE = 372
local STACK_BELOW = 540
local STACK_DISPLAYED = 420
local MAX_AMOUNT = 99
local UNDO_AT = UDim2.new(1, -PAD + 4, 0, PAD - 2)
-- Queue node: its centre column, and the breathing room the rail leaves above and below each node.
local NODE_X = 6 + 8 + 11
local RAIL_GAP = 11 + 3

-- Rarity names games commonly use, to their theme colour. Unknown rarities stay neutral.
local RARITY = {
	common = "RarityCommon", uncommon = "RarityUncommon", rare = "RarityRare", epic = "RarityEpic",
	legendary = "RarityLegendary", mythic = "RarityMythic", mythical = "RarityMythic", secret = "RaritySecret",
}

local function rarityToken(rarity: string?): string?
	return if type(rarity) == "string" then RARITY[string.lower((string.gsub(rarity, "%s", "")))] else nil
end

-- Stepper ends sit on a filled control, so they only show a fill of their own while engaged.
local STEP_LOOKS = {
	Idle = { "ControlHover", 1 },
	Hover = { "ControlHover", 0 },
	Press = { "ControlPress", 0 },
	Disabled = { "ControlHover", 1 },
}

local function motion(animate, name)
	return if animate then Theme.Motion[name] or 0.2 else nil
end

local function text(parent, props)
	props.Parent = parent
	return Factory.text(props)
end

local function plural(count, noun)
	return if count == 1 then `1 {noun}` else `{count} {noun}s`
end

local function glyphTone(state, lit)
	return if state == "Disabled" then "TextDisabled" elseif lit or state ~= "Idle" then "TextPrimary" else "TextSecondary"
end

local function line(parent, name, order, height)
	return Factory.new("Frame", { Name = name, Size = UDim2.new(1, 0, 0, height or LINE),
		BackgroundTransparency = 1, LayoutOrder = order, Parent = parent })
end

-- One renderer for every unit surface: the supplied asset, or a neutral silhouette while missing or loading.
-- SetRarity(token) washes the plate in the rarity colour and rings it, the way games frame unit art.
local function thumbnail(parent, size, cleanup)
	local root = Factory.new("Frame", { Name = "Thumbnail", Size = UDim2.fromOffset(size, size),
		Parent = parent, Theme = { BackgroundColor3 = "SurfaceActive" },
	}, { Factory.corner("SM") })
	local wash = Factory.new("Frame", { Name = "RarityWash", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1,
		Parent = root, Theme = { BackgroundColor3 = "SurfaceActive" } }, { Factory.corner("SM") })
	-- Opaque: a translucent stroke doubles up where its rounded corners meet the edges and the corners glow.
	local ring = Factory.stroke("SurfaceActive")
	ring.BorderStrokePosition = Enum.BorderStrokePosition.Inner
	ring.Enabled = false
	ring.Parent = root
	local fallback = Icons.create({ Icon = "person", Color = "TextMuted" }, math.round(size * 0.5), {
		Name = "Fallback", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Parent = root })
	local image = Factory.new("ImageLabel", { Name = "UnitImage", Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1, Image = "", ScaleType = Enum.ScaleType.Crop, Parent = root,
	}, { Factory.corner("SM") })
	local function loaded() fallback.Visible = image.Image == "" or not image.IsLoaded end
	cleanup:connect(image:GetPropertyChangedSignal("IsLoaded"), loaded)
	return {
		Instance = root,
		Set = function(_, uri) image.Image = uri or ""; loaded() end,
		SetRarity = function(_, token)
			ring.Enabled = token ~= nil
			wash.BackgroundTransparency = if token then 0.84 else 1
			if token then
				Theme.bind(ring, { Color = token })
				Theme.bind(wash, { BackgroundColor3 = token })
			end
		end,
		-- A step that is turned off: the art recedes along with its text.
		SetDimmed = function(_, dimmed)
			image.ImageTransparency = if dimmed then 0.55 else 0
		end,
	}
end

-- One line of unit metadata: the rarity in its own colour, then the placement limit, quiet.
local function metaLine(parent, position, size)
	return Factory.new("Frame", { Name = "Meta", Position = position, Size = size, BackgroundTransparency = 1,
		ClipsDescendants = true, Parent = parent }, { Factory.list(4, true) })
end

-- Refills a metaLine for this unit; returns whether the unit has anything to show there.
local function fillMeta(frame, unit)
	for _, child in frame:GetChildren() do
		if child:IsA("TextLabel") then child:Destroy() end
	end
	if unit.Rarity then
		text(frame, { Name = "Rarity", Text = unit.Rarity, Typography = "Description", Size = UDim2.fromOffset(0, 14),
			AutomaticSize = Enum.AutomaticSize.X, TextTruncate = Enum.TextTruncate.None, LayoutOrder = 1,
			Theme = { TextColor3 = rarityToken(unit.Rarity) or "TextMuted" } })
	end
	if unit.MaxPlace then
		text(frame, { Name = "Limit", Text = if unit.Rarity then `· max {unit.MaxPlace}` else `max {unit.MaxPlace}`,
			Typography = "Description", Size = UDim2.fromOffset(0, 14), AutomaticSize = Enum.AutomaticSize.X,
			TextTruncate = Enum.TextTruncate.None, LayoutOrder = 2, Theme = { TextColor3 = "TextMuted" } })
	end
	return unit.Rarity ~= nil or unit.MaxPlace ~= nil
end

local function summary(step)
	local parts = { if step.Action == "Place" then `Place ×{step.Count}` else `Upgrade → Lv {step.TargetLevel}` }
	if step.TargetSlot then table.insert(parts, `slot {step.TargetSlot}`) end
	if step.Delay > 0 then table.insert(parts, `after {step.Delay}s`) end
	if step.Condition then table.insert(parts, step.Condition) end
	return table.concat(parts, ", ")
end

-- The Input control's outline for the editor's own text fields: faint on hover, accent while typing, red while
-- the value is rejected. Returns a setter for that last state; focusing the field clears it.
local function outlined(box, field, cleanup)
	local stroke = Factory.stroke("Border", 1)
	stroke.Parent = box
	local hovered, focused, rejected = false, false, false
	local function paint()
		Theme.bind(stroke, { Color = if rejected then "Danger" elseif focused then "Accent" else "Border" })
		Animations.tween(stroke, { Transparency = if rejected or focused then 0.15 elseif hovered then 0.2 else 1 },
			Theme.Motion.Hover)
	end
	cleanup:connect(box.MouseEnter, function() hovered = true; paint() end)
	cleanup:connect(box.MouseLeave, function() hovered = false; paint() end)
	cleanup:connect(field.Focused, function() focused, rejected = true, false; paint() end)
	cleanup:connect(field.FocusLost, function() focused = false; paint() end)
	return function(invalid)
		rejected = invalid == true
		paint()
	end
end

-- Place / Upgrade on the shared segmented control, behind the methods the editors already call.
local function segmented(parent, onChange)
	local control = { value = "Place" }
	local inner = Primitives.segmented({ Name = "ActionChoice", Height = LINE, Value = "Place",
		Options = { { Id = "Place", Label = "Place" }, { Id = "Upgrade", Label = "Upgrade" } },
		OnChanged = function(value)
			control.value = value
			onChange(value)
		end })
	local track = inner.Instance
	track.Size, track.Parent = UDim2.new(1, -STEPPER - ROW_GAP, 0, LINE), parent
	Factory.new("UISizeConstraint", { MaxSize = Vector2.new(220, math.huge), Parent = track })
	-- A narrow pane leaves each segment about 55px; the shared 8px insets would truncate "Upgrade" there.
	for _, child in track:GetChildren() do
		local padding = child:FindFirstChildOfClass("UIPadding")
		if padding then padding.PaddingLeft, padding.PaddingRight = UDim.new(0, 2), UDim.new(0, 2) end
	end
	control.Instance = track
	-- Shows a step's action without reporting a change.
	function control:Set(value)
		self.value = if value == "Upgrade" then "Upgrade" else "Place"
		inner.Set(self.value, true)
	end
	function control:SetValue(value)
		inner.Set(if value == "Upgrade" then "Upgrade" else "Place")
	end
	function control:GetValue() return self.value end
	return control
end

-- − value + ; shows ×n for Place and Lv n for Upgrade, accepts typed digits. The shared stepper only shows a
-- bare number, so this one stays local and copies its look: each end fades when the range runs out.
local function stepper(parent, cleanup, onChange)
	local root = Factory.new("Frame", { Name = "Amount", Size = UDim2.fromOffset(STEPPER, LINE), Parent = parent,
		Theme = { BackgroundColor3 = "SurfaceActive" } }, { Factory.corner("MD") })
	local control = { Instance = root, value = 1, max = MAX_AMOUNT, prefix = "×", ends = {} }
	control.field = Factory.text({ ClassName = "TextBox", Name = "Value", Text = "×1", ClearTextOnFocus = false,
		Typography = "Section", TextXAlignment = Enum.TextXAlignment.Center, TextTruncate = Enum.TextTruncate.None,
		Position = UDim2.fromOffset(LINE, 0), Size = UDim2.new(1, -LINE * 2, 1, 0), Parent = root })
	outlined(root, control.field, cleanup)
	function control:Set(value)
		local number = tonumber(value) or tonumber(string.match(tostring(value), "%d+")) or self.value
		self.value = math.clamp(math.floor(number), 1, self.max)
		self.field.Text = if self.prefix == "Lv" then `Lv {self.value}` else `×{self.value}`
		self.ends.Decrease.Interactable, self.ends.Increase.Interactable = self.value > 1, self.value < self.max
	end
	function control:SetPrefix(prefix)
		self.prefix = prefix
		self:Set(self.value)
	end
	local function change(value)
		local before = control.value
		control:Set(value)
		if control.value ~= before and onChange then onChange(control.value) end
	end
	for _, spec in { { "Decrease", "minus", -1, 0 }, { "Increase", "plus-small", 1, 1 } } do
		local button = Factory.button({ Name = spec[1], AnchorPoint = Vector2.new(spec[4], 0), Position = UDim2.fromScale(spec[4], 0),
			Size = UDim2.fromOffset(LINE, LINE), Parent = root, Theme = { BackgroundColor3 = "ControlHover" } }, { Factory.corner("MD") })
		local glyph = Icons.create({ Icon = spec[2], Color = "TextSecondary" }, 14, { AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5), Parent = button })
		Interact.fill(button, STEP_LOOKS, cleanup)
		Interact.watch(button, function(state, animate)
			Interact.recolor(glyph, { TextColor3 = glyphTone(state) }, if animate then Interact.duration(state) else nil)
		end, cleanup)
		control.ends[spec[1]] = button
		cleanup:connect(button.Activated, function() change(control.value + spec[3]) end)
	end
	cleanup:connect(control.field.FocusLost, function() change(control.field.Text) end)
	control:Set(1)
	return control
end

-- Inline labelled text field. Returns the TextBox and the setter for its rejected outline.
local function chip(parent, cleanup, name, prefix, placeholder, position, size)
	local box = Factory.new("Frame", { Name = name, Position = position, Size = size, Parent = parent,
		Theme = { BackgroundColor3 = "SurfaceActive" } }, { Factory.corner("MD") })
	local inset = 10
	if prefix then
		text(box, { Text = prefix, Typography = "Hint", Position = UDim2.fromOffset(10, 0),
			Size = UDim2.fromOffset(#prefix * 7, LINE), Theme = { TextColor3 = "TextMuted" } })
		inset = 14 + #prefix * 7
	end
	local field = text(box, { ClassName = "TextBox", Name = "Field", Text = "", PlaceholderText = placeholder or "",
		ClearTextOnFocus = false, TextTruncate = Enum.TextTruncate.None, ClipsDescendants = true,
		Position = UDim2.fromOffset(inset, 0), Size = UDim2.new(1, -inset - 8, 1, 0),
		Theme = { PlaceholderColor3 = "TextMuted" } })
	return field, outlined(box, field, cleanup)
end

-- Delay and Slot share a line; Condition gets the full width under them so what is typed is never clipped.
local function optionFields(parent, cleanup, order)
	local block = Factory.new("Frame", { Name = "Options", Size = UDim2.new(1, 0, 0, OPTIONS),
		BackgroundTransparency = 1, LayoutOrder = order, Parent = parent })
	local fields = { Instance = block }
	local half = UDim2.new(0.5, -ROW_GAP / 2, 0, LINE)
	fields.delay, fields.rejectDelay = chip(block, cleanup, "Delay", "Delay", "0", UDim2.new(), half)
	fields.slot = chip(block, cleanup, "Slot", "Slot", "–", UDim2.new(0.5, ROW_GAP / 2, 0, 0), half)
	fields.condition = chip(block, cleanup, "Condition", "Condition", "Optional",
		UDim2.fromOffset(0, LINE + ROW_GAP), UDim2.new(1, 0, 0, LINE))
	return fields
end

-- Icon button that stays filled while the panel it opens is showing.
local function toggleButton(icon, size, cleanup)
	local button = Factory.button({ Name = icon, Size = UDim2.fromOffset(size, size),
		Theme = { BackgroundColor3 = "SurfaceHover" } }, { Factory.corner("MD") })
	local glyph = Icons.create({ Icon = icon, Color = "TextSecondary" }, 16, { AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5), Parent = button })
	local control = { Instance = button, on = false }
	local current = "Idle"
	local function paint(animate)
		local looks = if control.on then Interact.Looks.Control else Interact.Looks.Quiet
		local look = looks[current] or looks.Idle
		local duration = if animate then Interact.duration(current) else nil
		Interact.recolor(button, { BackgroundColor3 = look[1] }, duration)
		Animations.tween(button, { BackgroundTransparency = look[2] }, duration)
		Interact.recolor(glyph, { TextColor3 = glyphTone(current, control.on) }, duration)
	end
	Interact.watch(button, function(state, animate)
		current = state
		paint(animate)
	end, cleanup)
	Interact.press(button, 0.94, cleanup)
	function control:Set(on)
		self.on = on == true
		paint(true)
	end
	return control
end

local function readDelay(field)
	local raw = Util.trim(field.Text)
	local delay = if raw == "" then 0 else tonumber(raw)
	assert(delay and delay >= 0 and delay < math.huge, "Delay must be 0 or more seconds")
	return delay
end

-- The wrapped action reports whether it ran through, so callers can put things back when it did not.
function AutoPlay:_action(fn)
	return function(...)
		if self.disabled or self.destroyed then return false end
		self:_notice("")
		local ok, err = pcall(fn, ...)
		if not ok then self:_notice(string.gsub(tostring(err), "^.-:%d+: ", ""), "Danger") end
		return ok
	end
end

-- tone: the theme token the message is coloured with ("Danger", "Warning", "Success"); neutral when omitted.
function AutoPlay:_notice(message, tone)
	local label = self.message
	label.Text = message
	label.Visible = message ~= ""
	Theme.bind(label, { TextColor3 = tone or "TextSecondary" })
	self:_placeNotice()
	if label.Visible and self.ready then
		label.TextTransparency = 1
		Animations.tween(label, { TextTransparency = 0 }, Theme.Motion.Fade)
	end
end

-- Side by side, the notice shares the toolbar line with the preset controls most notices are about. A stacked
-- layout is too narrow for that, so there it gets a line of its own under them.
function AutoPlay:_placeNotice()
	local message, actions, badge = self.message, self.presetButtons, self.previewBadge
	local below = self.stacked == true and message.Visible
	local lift = if below then -NOTICE / 2 else 0
	self.toolbar.Size = UDim2.new(1, 0, 0, if below then TOOLBAR + NOTICE else TOOLBAR)
	actions.Position = UDim2.new(1, 0, 0.5, lift)
	if badge then badge.Position = UDim2.new(0, 0, 0.5, lift) end
	if below then
		message.Position, message.Size = UDim2.fromOffset(0, TOOLBAR), UDim2.new(1, 0, 0, NOTICE)
	else
		local scale = self.ctx.scale()
		local left = if badge then math.ceil(badge.AbsoluteSize.X / scale) + 8 else 0
		local right = math.ceil(actions.AbsoluteSize.X / scale) + 10
		message.Position, message.Size = UDim2.fromOffset(left, 0), UDim2.new(1, -left - right, 0, TOOLBAR)
	end
end

function AutoPlay:_control(class, parent, options, cleanup)
	options.Searchable = false
	local control = class.new(self.editCtx, parent, options)
	;(cleanup or self.cleanup):add(control)
	return control
end

function AutoPlay:_variantPicker(parent, order, onChange, cleanup)
	local picker = self:_control(Dropdown, parent, { Options = {}, Default = "", Width = 160, LayoutOrder = order,
		Callback = onChange }, cleanup)
	picker.Instance.AutomaticSize, picker.Instance.Size = Enum.AutomaticSize.None, UDim2.new(1, 0, 0, LINE)
	picker.widget.AutomaticSize, picker.widget.Size = Enum.AutomaticSize.None, UDim2.fromScale(1, 1)
	picker.field.Size = UDim2.fromScale(1, 1)
	return picker
end

-- When Auto Play is alone in its section, the group surface would wrap both panes; the panes draw their own.
function AutoPlay:_flattenHost(parent)
	local node = parent
	for _ = 1, 4 do
		node = node and node.Parent
		if node and node.Name == "Group" and node:IsA("Frame") then
			local cards = 0
			for _, child in node:GetChildren() do
				if child:IsA("GuiObject") then cards += 1 end
			end
			if cards ~= 1 then return end
			local group, alpha = node, node.BackgroundTransparency
			group.BackgroundTransparency = 1
			local padding = parent:FindFirstChildOfClass("UIPadding")
			local saved = if padding then { padding.PaddingTop, padding.PaddingRight, padding.PaddingBottom, padding.PaddingLeft } else nil
			if padding then
				padding.PaddingTop, padding.PaddingRight, padding.PaddingBottom, padding.PaddingLeft = UDim.new(), UDim.new(), UDim.new(), UDim.new()
			end
			self.cleanup:add(function()
				group.BackgroundTransparency = alpha
				if padding then padding.PaddingTop, padding.PaddingRight, padding.PaddingBottom, padding.PaddingLeft = table.unpack(saved) end
			end)
			return
		end
	end
end

function AutoPlay.new(ctx, parent, options)
	options = table.clone(options or {})
	assert(options.UnitCatalog == nil or type(options.UnitCatalog) == "table", "UnitCatalog must be an array")
	assert(options.CatalogProvider == nil or type(options.CatalogProvider) == "function", "CatalogProvider must be a function")
	assert(options.Callback == nil or type(options.Callback) == "function", "Callback must be a function")
	local catalog = Catalog.new(options.UnitCatalog or {})
	local default = Steps.normalizeState({ Steps = options.Default or {}, Presets = {} })
	local self = setmetatable(Control.new(ctx, parent, { LayoutOrder = options.LayoutOrder }, true), AutoPlay)
	self.options, self.catalog = options, catalog
	self.rows, self.unitRows = {}, {}
	self.Instance.Name = options.Id or "AutoPlay"
	self.Instance:SetAttribute("NoWindowDrag", true)
	self.widget:FindFirstChildOfClass("UIListLayout").Padding = UDim.new(0, 10)
	self.editCtx = setmetatable({ store = Store.new() }, { __index = ctx })
	self.catalogCleanup = self.cleanup:add(Cleanup.new())
	self.queueCleanup = self.cleanup:add(Cleanup.new())
	self.id = ctx.store:define(options.Id, default, Steps.normalizeState)
	local value = ctx.store:get(self.id)
	self.steps, self.presets = Steps.new(value.Steps), value.Presets
	self.cleanup:add(function() ctx.store:remove(self.id) end)
	self.cleanup:add(function()
		if self.menu then self.menu.close() end
		if self.savePopup then self.savePopup.close() end
		if self.confirmPopup then self.confirmPopup.close() end
		if self.stopSpin then self.stopSpin() end
	end)
	self:_flattenHost(parent)
	self:_buildToolbar()

	-- Touch screens have no hover, so the per-row reorder buttons stay on show there.
	self.touchOnly = UserInputService.TouchEnabled == true and UserInputService.MouseEnabled ~= true
	-- The open step's fill: frosted on glass panes, solid otherwise.
	self.activeAlpha = if ctx.glass == true then Theme.Glass.Selection else 0
	self.panels = Factory.new("Frame", { Name = "Panels", Size = UDim2.new(1, 0, 0, MIN_PANE),
		BackgroundTransparency = 1, LayoutOrder = 2, Parent = self.widget })
	for _, name in { "UnitLibrary", "ExecutionQueue" } do
		self[if name == "UnitLibrary" then "left" else "right"] = Primitives.panel({ Name = name,
			Size = UDim2.fromOffset(200, MIN_PANE), ClipsDescendants = true, Parent = self.panels }, ctx.glass == true)
	end
	self:_buildLibrary()
	self:_buildDock()
	self:_buildQueue()

	local node = self.Instance.Parent
	while node and not node:IsA("ScrollingFrame") do node = node.Parent end
	self.viewport = node
	if node then
		self.cleanup:connect(node:GetPropertyChangedSignal("AbsoluteWindowSize"), function() self:_fit(false) end)
	end
	self.cleanup:connect(self.panels:GetPropertyChangedSignal("AbsoluteSize"), function()
		if self.panels.AbsoluteSize.X ~= self.lastWidth then self:_fit(false) end
	end)
	self.cleanup:add(ctx.store:observe(self.id, function(state)
		self.presets = state.Presets
		if not self.publishing then self.steps:SetSteps(state.Steps) end
		self:_renderQueue()
		self:_renderPresets()
		if not self.publishing then self:_selectStep(self.selectedStep) end
	end))
	if options.CatalogProvider then self:_setLoading(true) end
	self:_renderCatalog()
	self:_renderQueue()
	self:_renderPresets()
	self:_fit(false)
	self.ready = true
	self:register("auto play unit placement queue")
	if options.CatalogProvider then
		task.spawn(function()
			local ok, records = pcall(options.CatalogProvider)
			if self.destroyed then return end
			if ok then ok, records = pcall(self.SetCatalog, self, records) end
			if not ok then
				warn(`[MacUI Auto Play] catalog provider failed: {records}`)
				self:_setLoading(false, true)
				self:_filterCatalog()
				self:_notice("Units could not be loaded.", "Danger")
			end
		end)
	end
	return self
end

function AutoPlay:_buildToolbar()
	local bar = Factory.new("Frame", { Name = "Presets", Size = UDim2.new(1, 0, 0, TOOLBAR),
		BackgroundTransparency = 1, LayoutOrder = 1, Parent = self.widget })
	self.toolbar = bar
	if self.options.Preview then
		local badge = Display.badge("Preview", "Accent")
		badge.AnchorPoint, badge.Position, badge.Parent = Vector2.new(0, 0.5), UDim2.fromScale(0, 0.5), bar
		self.previewBadge = badge
		self.cleanup:add(Display.tooltip(self.ctx.popups, badge, "Sample units and steps. Nothing runs in game."))
	end
	local actions = Factory.new("Frame", { Name = "Actions", AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.fromScale(1, 0.5),
		Size = UDim2.fromOffset(0, 28), AutomaticSize = Enum.AutomaticSize.X, BackgroundTransparency = 1, Parent = bar,
	}, { Factory.list(6, true) })
	self.presetButtons = actions
	self.preset = self:_control(Dropdown, actions, { Options = {}, Default = "", Width = 150, LayoutOrder = 1,
		Callback = function(name) self:_presetChosen(name) end })
	self.preset.Instance.AutomaticSize, self.preset.Instance.Size = Enum.AutomaticSize.None, UDim2.fromOffset(150, LINE)
	self.save = Button.make({ Text = "Save", LayoutOrder = 2 })
	self.save.Parent = actions
	self.cleanup:connect(self.save.Activated, self:_action(function() self:_save() end))
	self.presetMenu = Display.iconButton("three-dots-horizontal", LINE)
	self.presetMenu.Name, self.presetMenu.LayoutOrder, self.presetMenu.Parent = "PresetMenu", 3, actions
	self.cleanup:connect(self.presetMenu.Activated, function()
		local name = self.preset:GetValue()
		self:_menu(self.presetMenu, {
			-- Choosing a preset already loads it; this puts the saved version back after edits.
			{ Name = "Load", Text = "Reload preset", Disabled = not self.presets[name], Callback = function() self:_loadPreset(name) end },
			{ Name = "SaveAs", Text = "Save as new preset", Callback = function() self:_saveAs() end },
			{ Divider = true },
			{ Name = "Reset", Text = "Clear queue", Danger = true, Callback = function() self:_clearQueue() end },
		})
	end)
	self.message = text(bar, { Name = "Notice", Typography = "Description", TextXAlignment = Enum.TextXAlignment.Right,
		Size = UDim2.new(1, 0, 0, TOOLBAR), Visible = false, Theme = { TextColor3 = "TextSecondary" } })
end

function AutoPlay:_buildLibrary()
	local left = self.left
	-- Title and count read as one heading, the same way the queue's does.
	local titles = Factory.new("Frame", { Position = UDim2.fromOffset(PAD, PAD), Size = UDim2.new(1, -PAD * 2, 0, HEAD),
		BackgroundTransparency = 1, Parent = left }, { Factory.list(8, true) })
	text(titles, { Text = "Units", Typography = "Feature", Size = UDim2.fromOffset(0, HEAD), AutomaticSize = Enum.AutomaticSize.X,
		TextTruncate = Enum.TextTruncate.None, LayoutOrder = 1 })
	self.libraryCount = text(titles, { Typography = "Description", Size = UDim2.fromOffset(0, HEAD),
		AutomaticSize = Enum.AutomaticSize.X, TextTruncate = Enum.TextTruncate.None, LayoutOrder = 2,
		Theme = { TextColor3 = "TextMuted" } })
	local search = Primitives.search({ Name = "Search", Placeholder = "Search units", Height = LINE })
	search.Instance.Position, search.Instance.Size = UDim2.fromOffset(PAD, PAD + HEAD + 8), UDim2.new(1, -PAD * 2, 0, LINE)
	search.Instance.Parent = left
	self.search = search.Box
	self.cleanup:connect(self.search:GetPropertyChangedSignal("Text"), function() self:_filterCatalog() end)
	self.cleanup:connect(self.search.FocusLost, self:_action(function(enter)
		local first = self.visibleList and self.visibleList[1]
		if enter and first then self:_selectUnit(first.UnitId) end
	end))
	self.library = Factory.new("ScrollingFrame", { Name = "Units", Position = UDim2.fromOffset(6, LIST_TOP),
		Size = UDim2.new(1, -12, 0, UNIT_ROW), BackgroundTransparency = 1, CanvasSize = UDim2.new(),
		ScrollingDirection = Enum.ScrollingDirection.Y, ScrollBarThickness = 3, Parent = left,
		Theme = { ScrollBarImageColor3 = "Border" } })
	local glass = self.ctx.glass == true
	self.pill = Factory.new("Frame", { Name = "Selection", Size = UDim2.new(1, -6, 0, UNIT_ROW), Visible = false,
		BackgroundTransparency = if glass then Theme.Glass.Selection else 0,
		Parent = self.library, Theme = { BackgroundColor3 = "SurfaceActive" } }, { Factory.corner("MD") })
	if glass then
		-- The sidebar's selection look: a frosted pill and its rim, kept inside since the scrolling list clips.
		local rim = Factory.rim()
		rim.BorderStrokePosition = Enum.BorderStrokePosition.Inner
		rim.Parent = self.pill
	else
		-- A solid pill has no rim, so an accent marker says which unit is chosen.
		Factory.new("Frame", { Name = "Marker", AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 0, 0.5, 0),
			Size = UDim2.fromOffset(3, 16), Parent = self.pill, Theme = { BackgroundColor3 = "Accent" } }, { Factory.round() })
	end
	-- One placeholder for "nothing to list": its title and hint say whether that is an empty inventory, a search
	-- with no hits or a failed load. catalogEmpty stays the title label.
	local empty = Display.empty({ Icon = "person", Title = "No units available.",
		Hint = "Units you own in the game will show up here.", Height = EMPTY })
	empty.Name, empty.Size, empty.Visible, empty.Parent = "CatalogEmpty", UDim2.new(1, -6, 0, EMPTY), false, self.library
	self.catalogState = empty
	self.catalogEmpty, self.catalogHint = empty:FindFirstChild("Title"), empty:FindFirstChild("Hint")
	self.catalogBusy = Factory.new("Frame", { Name = "CatalogLoading", Size = UDim2.new(1, -6, 0, EMPTY),
		BackgroundTransparency = 1, Visible = false, Parent = self.library,
	}, { Factory.list(8, true, { HorizontalAlignment = Enum.HorizontalAlignment.Center }) })
	self.spinner = Icons.create({ Icon = "arrow-spin-clockwise", Color = "TextMuted" }, 16, { LayoutOrder = 1, Parent = self.catalogBusy })
	text(self.catalogBusy, { Text = "Loading units…", Typography = "Description", Size = UDim2.fromOffset(0, 18),
		AutomaticSize = Enum.AutomaticSize.X, TextTruncate = Enum.TextTruncate.None, LayoutOrder = 2,
		Theme = { TextColor3 = "TextMuted" } })
end

-- A catalog that is still on its way is not an empty one: the list shows a spinner until it lands or fails.
function AutoPlay:_setLoading(loading, failed)
	self.loading, self.catalogFailed = loading, failed == true
	if self.stopSpin then
		self.stopSpin()
		self.stopSpin = nil
	end
	if loading and not Animations.reducedMotion then self.stopSpin = Animations.spin(self.spinner) end
end

-- Docked add-step editor pinned to the bottom of the library pane.
function AutoPlay:_buildDock()
	local dock = Factory.new("Frame", { Name = "UnitEditor", AnchorPoint = Vector2.new(0, 1), Position = UDim2.fromScale(0, 1),
		Size = UDim2.new(1, 0, 0, HINT), BackgroundTransparency = 1, ClipsDescendants = true, Parent = self.left })
	Factory.new("Frame", { Name = "Divider", Position = UDim2.fromOffset(PAD, 0), Size = UDim2.new(1, -PAD * 2, 0, 1),
		BackgroundTransparency = 0.45, Parent = dock, Theme = { BackgroundColor3 = "Border" } })
	self.editorHint = text(dock, { Text = "Pick a unit to add it to the queue.", Typography = "Description",
		Position = UDim2.fromOffset(PAD, 0), Size = UDim2.new(1, -PAD * 2, 0, HINT), Theme = { TextColor3 = "TextMuted" } })
	-- The fields scroll when the pane is too short for all of them; the Add row stays pinned under them.
	local body = Factory.new("ScrollingFrame", { Name = "Body", Position = UDim2.fromOffset(PAD - INSET, PAD - INSET),
		Size = UDim2.new(1, -PAD * 2 + INSET + GUTTER, 1, -DOCK_CHROME + INSET * 2), BackgroundTransparency = 1,
		CanvasSize = UDim2.new(), ScrollingDirection = Enum.ScrollingDirection.Y, ScrollBarThickness = 3,
		Visible = false, Parent = dock, Theme = { ScrollBarImageColor3 = "Border" },
	}, { Factory.list(ROW_GAP), Factory.padding(INSET, GUTTER, INSET, INSET) })
	local submit = Factory.new("Frame", { Name = "StepActions", AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, PAD, 1, -PAD),
		Size = UDim2.new(1, -PAD * 2, 0, LINE), BackgroundTransparency = 1, Visible = false, Parent = dock })
	local composer = { root = dock, body = body, actions = submit, overflow = 0 }

	local head = line(body, "Selected", 1)
	composer.icon = thumbnail(head, LINE, self.cleanup)
	composer.name = text(head, { Typography = "Section", Position = UDim2.fromOffset(38, -1), Size = UDim2.new(1, -38, 0, 16) })
	-- Same rarity line as the list, so the unit reads the same in both places.
	composer.metadata = metaLine(head, UDim2.fromOffset(38, 15), UDim2.new(1, -38, 0, 14))

	local controls = line(body, "ActionRow", 2)
	composer.action = segmented(controls, function(action)
		composer.amount:SetPrefix(if action == "Place" then "×" else "Lv")
	end)
	composer.amount = stepper(controls, self.cleanup)
	composer.amount.Instance.AnchorPoint, composer.amount.Instance.Position = Vector2.new(1, 0), UDim2.fromScale(1, 0)

	composer.variantRow = line(body, "VariantRow", 3)
	composer.variant = self:_variantPicker(composer.variantRow, 1, function(variant)
		if composer.unitId then composer.icon:Set(self.catalog:Image(composer.unitId, variant)) end
	end)

	local options = optionFields(body, self.cleanup, 4)
	options.Instance.Visible = false
	composer.optionsRow = options.Instance
	composer.delay, composer.slot, composer.condition = options.delay, options.slot, options.condition
	composer.rejectDelay = options.rejectDelay

	local more = toggleButton("three-sliders-horizontal", LINE, self.cleanup)
	more.Instance.Name, more.Instance.Parent = "MoreOptions", submit
	composer.more, composer.moreToggle = more.Instance, more
	composer.pending = Factory.new("Frame", { Name = "Pending", AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -3, 0, 3),
		Size = UDim2.fromOffset(6, 6), Visible = false, Parent = more.Instance, Theme = { BackgroundColor3 = "Accent" } },
		{ Factory.round() })
	self.cleanup:add(Display.tooltip(self.ctx.popups, composer.more, "Delay, slot and condition"))
	self.cleanup:connect(composer.more.Activated, function()
		self:_showOptions(not composer.optionsRow.Visible)
	end)
	local add, addLabel = Button.make({ Text = "Add to queue", Variant = "Primary" })
	add.AutomaticSize, add.Position, add.Size, add.Parent = Enum.AutomaticSize.None, UDim2.fromOffset(LINE + ROW_GAP, 0),
		UDim2.new(1, -LINE - ROW_GAP, 0, LINE), submit
	composer.add = add
	self.cleanup:connect(add.Activated, self:_action(function()
		if not pcall(readDelay, composer.delay) then
			-- Point at the field that is about to be rejected, even when the options are folded away.
			if not composer.optionsRow.Visible then self:_showOptions(true) end
			composer.rejectDelay(true)
		end
		self:AddStep(self:_composerFields(composer))
		addLabel.Text = "Added"
		task.delay(0.9, function() if addLabel.Parent then addLabel.Text = "Add to queue" end end)
	end))
	self.addComposer = composer
end

function AutoPlay:_showOptions(visible)
	local composer = self.addComposer
	composer.optionsRow.Visible = visible
	composer.moreToggle:Set(visible)
	-- Folded options still apply to the next step, so the toggle says when they hold something.
	composer.pending.Visible = not visible
		and (composer.delay.Text ~= "" or composer.slot.Text ~= "" or composer.condition.Text ~= "")
	self:_fit(true)
	if visible then
		-- A capped composer scrolls: bring the fields that just appeared into view.
		Animations.tween(composer.body, { CanvasPosition = Vector2.new(0, composer.overflow) }, Theme.Motion.Expand)
	end
end

function AutoPlay:_composerFields(composer)
	composer.amount:Set(composer.amount.field.Text)
	local place = composer.action.value == "Place"
	return { UnitId = composer.unitId, VariantId = composer.variant:GetValue(), Action = composer.action.value,
		Count = if place then composer.amount.value else nil, TargetLevel = if place then nil else composer.amount.value,
		Delay = readDelay(composer.delay), TargetSlot = Util.trim(composer.slot.Text),
		Condition = Util.trim(composer.condition.Text), Enabled = true }
end

function AutoPlay:_buildQueue()
	local right = self.right
	local titles = Factory.new("Frame", { Position = UDim2.fromOffset(PAD, PAD), Size = UDim2.new(1, -PAD * 2 - 70, 0, HEAD),
		BackgroundTransparency = 1, Parent = right }, { Factory.list(8, true) })
	self.queueTitle = text(titles, { Text = "Queue", Typography = "Feature", Size = UDim2.fromOffset(0, HEAD),
		AutomaticSize = Enum.AutomaticSize.X, TextTruncate = Enum.TextTruncate.None, LayoutOrder = 1 })
	self.queueCount = text(titles, { Typography = "Description", Size = UDim2.fromOffset(0, HEAD),
		AutomaticSize = Enum.AutomaticSize.X, TextTruncate = Enum.TextTruncate.None, LayoutOrder = 2,
		Theme = { TextColor3 = "TextMuted" } })
	self.undo, self.undoLabel = Button.make({ Text = "Undo", Variant = "Ghost" })
	self.undo.AnchorPoint, self.undo.Position, self.undo.Visible, self.undo.Parent = Vector2.new(1, 0), UNDO_AT, false, right
	self.undoShown = false
	self.cleanup:connect(self.undo.Activated, self:_action(function() self:Undo() end))
	self.queue = Factory.new("ScrollingFrame", { Name = "Steps", Position = UDim2.fromOffset(0, QUEUE_TOP),
		Size = UDim2.new(1, 0, 0, STEP_ROW), BackgroundTransparency = 1, CanvasSize = UDim2.new(),
		ScrollingDirection = Enum.ScrollingDirection.Y, ScrollBarThickness = 3, Parent = right,
		Theme = { ScrollBarImageColor3 = "Border" } })
	-- The timeline is drawn between nodes, one segment per gap, so translucent nodes never show a line through them.
	self.rail = Factory.new("Frame", { Name = "Rail", Size = UDim2.fromScale(1, 0), BackgroundTransparency = 1,
		ZIndex = 0, Parent = self.queue })
	self.railSegments = {}
	self.queueEmpty = Display.empty({ Icon = "list-bulleted", Title = "No steps yet",
		Hint = "Pick a unit, then add it to the queue." })
	self.queueEmpty.Name, self.queueEmpty.Position = "QueueEmpty", UDim2.fromOffset(0, QUEUE_TOP)
	self.queueEmpty.Size, self.queueEmpty.Parent = UDim2.new(1, 0, 1, -QUEUE_TOP - PAD), right
end

-- Undo exists only after a removal, so it eases in and out instead of popping.
function AutoPlay:_showUndo(visible, animate)
	if visible == self.undoShown then return end
	self.undoShown = visible
	local duration = motion(animate, "Fade")
	if visible then
		self.undo.Visible = true
		if animate then
			self.undo.Position = UDim2.new(1, -PAD + 12, 0, PAD - 2)
			self.undoLabel.TextTransparency = 1
		end
		Animations.tween(self.undo, { Position = UNDO_AT }, duration)
		Animations.tween(self.undoLabel, { TextTransparency = 0 }, duration)
	else
		local tween = Animations.tween(self.undoLabel, { TextTransparency = 1 }, duration)
		local function hide()
			if not self.undoShown then self.undo.Visible = false end
		end
		if tween then tween.Completed:Once(hide) else hide() end
	end
end

function AutoPlay:_fieldsHeight(): number
	local composer = self.addComposer
	local height = LINE + ROW_GAP + LINE
	if composer.variantRow.Visible then height += ROW_GAP + LINE end
	if composer.optionsRow.Visible then height += ROW_GAP + OPTIONS end
	return height
end

-- What the composer wants; _fit caps it so the unit list keeps its rows.
function AutoPlay:_dockHeight(): number
	return if self.addComposer.unitId then self:_fieldsHeight() + DOCK_CHROME else HINT
end

-- Add mode keeps the chosen action and amount between units; edit mode loads the step.
function AutoPlay:_showComposer(composer, unitId)
	local unit = self.catalog:Get(unitId)
	local changed = composer.unitId ~= (if unit then unitId else nil)
	composer.unitId = if unit then unitId else nil
	composer.body.Visible = unit ~= nil
	composer.actions.Visible = unit ~= nil
	self.editorHint.Visible = unit == nil
	if unit then
		composer.name.Text = unit.Name
		composer.metadata.Visible = fillMeta(composer.metadata, unit)
		composer.name.Position = UDim2.fromOffset(38, if composer.metadata.Visible then -1 else 6)
		local variants = { { Value = "", Label = "Base" } }
		for _, variant in unit.Variants do table.insert(variants, { Value = variant.VariantId, Label = variant.Name }) end
		composer.variant:SetOptions(variants)
		composer.variant:SetValue("")
		composer.variantRow.Visible = #unit.Variants > 0
		composer.icon:Set(self.catalog:Image(unitId, ""))
		composer.icon:SetRarity(rarityToken(unit.Rarity))
		if changed and self.ready then
			local labels = { composer.name }
			for _, child in composer.metadata:GetChildren() do
				if child:IsA("TextLabel") then table.insert(labels, child) end
			end
			for _, label in labels do
				label.TextTransparency = 1
				Animations.tween(label, { TextTransparency = 0 }, Theme.Motion.Page)
			end
		end
	end
	self:_fit(self.ready and changed)
end

function AutoPlay:_selectUnit(unitId)
	self.selectedUnit = unitId
	self:_showComposer(self.addComposer, unitId)
	self:_paintSelection(true)
end

-- A queue row is filled while its editor is open, and answers the pointer otherwise.
function AutoPlay:_paintRow(row, animate)
	local active = row.id == self.selectedStep
	if not row.flashing then
		Theme.bind(row.root, { BackgroundColor3 = "SurfaceHover" })
		Animations.tween(row.root, {
			BackgroundTransparency = if active then self.activeAlpha or 0 elseif row.state == "Press" then 0.15
				elseif row.state == "Hover" then 0.45 else 1,
		}, motion(animate, if row.state == "Press" then "Press" else "Hover"))
	end
	if row.active ~= active then
		row.active = active
		local duration = motion(animate, "Select")
		Interact.recolor(row.tint, { BackgroundColor3 = if active then "Accent" else "TextPrimary" }, duration)
		Animations.tween(row.tint, { BackgroundTransparency = if active then 0 else 0.9 }, duration)
		Interact.recolor(row.order, { TextColor3 = if active then "OnAccent" else "TextSecondary" }, duration)
	end
	self:_paintReorder(row)
end

-- Only one row counts as hovered: rows move under a still pointer while reordering, and a missed MouseLeave
-- must not leave controls on show elsewhere.
function AutoPlay:_hoverRow(row)
	local previous = self.hoveredRow
	self.hoveredRow = row
	if previous and previous ~= row and self.rows[previous.id] == previous then self:_paintReorder(previous) end
	if row then self:_paintReorder(row) end
end

-- ↑ ↓ appear on the row under the pointer or open in the editor, so the list is not a column of arrows.
function AutoPlay:_paintReorder(row)
	-- The row's first paint runs while it is being built, before its buttons exist.
	if not row.up then return end
	local show = self.touchOnly or row.id == self.selectedStep or self.hoveredRow == row
	row.up.Visible, row.down.Visible = show, show
end

-- The sliding pill marks the selected unit, so only the other rows answer the pointer with a fill.
function AutoPlay:_paintUnit(tile, animate)
	local alpha = 1
	if tile.id ~= self.selectedUnit then
		alpha = if tile.state == "Press" then 0.1 elseif tile.state == "Hover" then 0.45 else 1
	end
	Animations.tween(tile.select, { BackgroundTransparency = alpha }, motion(animate, if tile.state == "Press" then "Press" else "Hover"))
end

function AutoPlay:_paintSelection(animate)
	for _, row in self.rows do self:_paintRow(row, animate) end
	for _, tile in self.unitRows do self:_paintUnit(tile, animate) end
	self:_placePill(animate)
end

function AutoPlay:_placePill(animate)
	local tile = self.unitRows[self.selectedUnit]
	local visible = tile ~= nil and tile.select.Visible
	if visible then
		local goal = UDim2.fromOffset(0, tile.y)
		Animations.tween(self.pill, { Position = goal }, if self.pill.Visible then motion(animate, "Select") else nil)
	end
	self.pill.Visible = visible
end

-- items: Primitives.menu rows. Their callbacks run as actions, so a failure shows up as a notice.
function AutoPlay:_menu(anchor, items)
	if self.menu then self.menu.close() return end
	for _, item in items do
		if item.Callback then item.Callback = self:_action(item.Callback) end
	end
	self.menu = Primitives.menu(self.ctx.popups, anchor, items, { Name = "AutoPlayMenu", Width = 184,
		OnClose = function() self.menu = nil end })
end

-- The hub window when there is one, so a confirmation dims it the way the window's own dialogs do.
function AutoPlay:_host()
	local window, outermost
	local node = self.Instance.Parent
	while node do
		if node:IsA("GuiObject") then
			outermost = node
			if node.Name == "Window" then window = node end
		end
		node = node.Parent
	end
	return window or outermost, window ~= nil
end

-- Loading a preset or clearing replaces every step and drops Undo, so a queue with steps in it asks first.
-- declined runs when the user backs out or the replacement fails.
function AutoPlay:_replaceQueue(title, detail, confirmText, apply, declined)
	local run = self:_action(apply)
	local function decline()
		if declined and not self.destroyed then declined() end
	end
	local function confirm()
		if not run() then decline() end
	end
	if #self.steps.records == 0 then
		confirm()
		return
	end
	local within, isWindow = self:_host()
	-- Loaded on first use: nothing else here needs a dialog.
	local Dialog = require(Components.Parent.Overlays.Dialog)
	self.confirmPopup = Dialog.confirm(self.ctx.popups, within, { Title = title, Content = detail, ConfirmText = confirmText,
		Destructive = true, WindowLocal = isWindow, OnConfirm = confirm, OnCancel = decline })
end

function AutoPlay:_loadPreset(name, declined)
	assert(self.presets[name], "Choose a saved preset")
	self:_replaceQueue(`Load "{name}"?`,
		`This replaces the {plural(#self.steps.records, "step")} in the queue and can't be undone.`, "Load preset", function()
			self:LoadPreset(name)
			self:_notice(`Loaded "{name}".`, "Success")
		end, declined)
end

function AutoPlay:_clearQueue()
	self:_replaceQueue("Clear the queue?",
		`This removes {plural(#self.steps.records, "step")} from the queue and can't be undone.`, "Clear queue", function()
			self:SetSteps({})
		end)
end

-- Picking a preset loads it. The dropdown already shows the pick, so backing out puts the previous one back.
function AutoPlay:_presetChosen(name)
	if self.presetSync then return end
	self.preset:Close()
	local previous = self.activePreset
	local function restore() self:_showPreset(previous) end
	if type(name) ~= "string" or not self.presets[name] then
		restore()
		return
	end
	self:_loadPreset(name, restore)
end

-- Shows the preset in use without that counting as a pick in the dropdown.
function AutoPlay:_showPreset(name)
	self.activePreset = if name ~= nil and self.presets[name] then name else nil
	self.presetSync = true
	self.preset:SetValue(self.activePreset or "")
	self.presetSync = false
	self:_presetLabel()
end

function AutoPlay:_save()
	local name = self.preset:GetValue()
	if name == nil or name == "" then
		self:_saveAs()
		return
	end
	self:SavePreset(name)
	self:_savedNotice(name)
end

-- Without a store that persists, a saved preset only lasts until the hub closes: say so, as a caution.
function AutoPlay:_savedNotice(name)
	local adapter = self.ctx.store.adapter
	if adapter and adapter.Save then
		self:_notice(`Saved "{name}".`, "Success")
	else
		self:_notice(`Saved "{name}" for this session.`, "Warning")
	end
end

function AutoPlay:_saveAs()
	if self.savePopup then self.savePopup.close() end
	local cleanup = Cleanup.new()
	local box = PopupManager.surface(240, { Name = "SavePreset" })
	Factory.padding(10).Parent = box
	Factory.list(8).Parent = box
	text(box, { Text = "Preset name", Typography = "Hint", Size = UDim2.new(1, 0, 0, 16), LayoutOrder = 1,
		Theme = { TextColor3 = "TextMuted" } })
	local count = 0
	for _ in self.presets do count += 1 end
	local input = text(box, { ClassName = "TextBox", Name = "Name", Text = if count == 0 then "Default" else `Preset {count + 1}`,
		ClearTextOnFocus = false, TextTruncate = Enum.TextTruncate.None, Size = UDim2.new(1, 0, 0, LINE), LayoutOrder = 2,
		BackgroundTransparency = 0, Theme = { BackgroundColor3 = "SurfaceActive" } })
	Factory.corner("MD").Parent = input
	Factory.padding(0, 10).Parent = input
	local reject = outlined(input, input, cleanup)
	-- Said under the field it is about: the toolbar notice would sit behind this popup.
	local problem = text(box, { Text = "Enter a preset name", Typography = "Description", Size = UDim2.new(1, 0, 0, 16),
		LayoutOrder = 3, Visible = false, Theme = { TextColor3 = "Danger" } })
	local actions = Factory.new("Frame", { Size = UDim2.new(1, 0, 0, LINE), BackgroundTransparency = 1, LayoutOrder = 4, Parent = box },
		{ Factory.list(6, true, { HorizontalAlignment = Enum.HorizontalAlignment.Right }) })
	local save = Button.make({ Text = "Save preset", Variant = "Primary" })
	save.Parent = actions
	local function submit()
		local name = Util.trim(input.Text)
		problem.Visible = name == ""
		reject(name == "")
		if name == "" then return end
		self:_action(function()
			self:SavePreset(name)
			if self.savePopup then self.savePopup.close() end
			self:_savedNotice(name)
		end)()
	end
	cleanup:connect(save.Activated, submit)
	cleanup:connect(input.FocusLost, function(enter) if enter then submit() end end)
	self.savePopup = self.ctx.popups:open({ content = box, anchor = self.presetButtons, align = "right",
		onClose = function()
			self.savePopup = nil
			cleanup:clean()
		end })
	task.defer(function() if input.Parent and input.CaptureFocus then input:CaptureFocus() end end)
end

function AutoPlay:_presetLabel()
	local value = self.preset:GetValue()
	if value == nil or value == "" then
		self.preset.valueLabel.Text = if next(self.presets) then "Choose preset" else "No presets"
		Theme.bind(self.preset.valueLabel, { TextColor3 = "TextMuted" })
	end
end

function AutoPlay:_renderCatalog()
	self.catalogCleanup:clean()
	table.clear(self.unitRows)
	for _, unit in self.catalog.units do
		local cleanup = self.catalogCleanup:add(Cleanup.new())
		local select = cleanup:add(Factory.button({ Name = unit.UnitId, Size = UDim2.new(1, -6, 0, UNIT_ROW),
			Parent = self.library, Theme = { BackgroundColor3 = "SurfaceHover" } }, { Factory.corner("MD") }))
		local icon = thumbnail(select, LINE, cleanup)
		icon.Instance.Position = UDim2.fromOffset(10, (UNIT_ROW - LINE) // 2)
		icon:Set(self.catalog:Image(unit.UnitId))
		icon:SetRarity(rarityToken(unit.Rarity))
		local meta = metaLine(select, UDim2.fromOffset(48, 21), UDim2.new(1, -56, 0, 14))
		local hasMeta = fillMeta(meta, unit)
		meta.Visible = hasMeta
		text(select, { Text = unit.Name, Typography = "Section", Position = UDim2.fromOffset(48, if hasMeta then 4 else 11),
			Size = UDim2.new(1, -56, 0, 17) })
		local tile = { id = unit.UnitId, select = select, icon = icon, y = 0, state = "Idle" }
		cleanup:connect(select.Activated, self:_action(function() self:_selectUnit(unit.UnitId) end))
		Interact.watch(select, function(state, animate)
			tile.state = state
			self:_paintUnit(tile, animate)
		end, cleanup)
		self.unitRows[unit.UnitId] = tile
	end
	self:_filterCatalog()
end

function AutoPlay:_filterCatalog()
	if not self.search then return end
	local matches = self.catalog:Search(self.search.Text)
	self.visibleList = matches
	for _, tile in self.unitRows do tile.select.Visible = false end
	for index, unit in matches do
		local tile = self.unitRows[unit.UnitId]
		tile.y = (index - 1) * (UNIT_ROW + 2)
		tile.select.Visible = true
		Animations.tween(tile.select, { Position = UDim2.fromOffset(0, tile.y) }, motion(self.ready, "Select"))
	end
	self.visibleUnits = #matches
	self.library.CanvasSize = UDim2.fromOffset(0, if #matches == 0 then EMPTY else #matches * (UNIT_ROW + 2) - 2)
	local total = #self.catalog.units
	local busy = self.loading == true and total == 0
	local failed = self.catalogFailed == true and total == 0
	self.libraryCount.Text = if busy then "" else plural(total, "unit")
	self.catalogBusy.Visible = busy
	self.catalogState.Visible = #matches == 0 and not busy
	self.catalogEmpty.Text = if failed then "Units could not be loaded." elseif total == 0 then "No units available." else "No matching units."
	self.catalogHint.Text = if failed then "Restart the hub to try again."
		elseif total == 0 then "Units you own in the game will show up here."
		else "Try another name or rarity."
	Theme.bind(self.catalogEmpty, { TextColor3 = if failed then "Danger" else "TextSecondary" })
	self:_paintSelection(self.ready)
	self:_fit(false)
end

function AutoPlay:_queueRow(id)
	local cleanup = self.queueCleanup:add(Cleanup.new())
	local root = cleanup:add(Factory.new("Frame", { Name = id, Size = UDim2.new(1, -12, 0, STEP_ROW), Position = UDim2.fromOffset(6, 0),
		BackgroundTransparency = 1, ClipsDescendants = true, Parent = self.queue,
		Theme = { BackgroundColor3 = "SurfaceHover" } }, { Factory.corner("MD") }))
	local select = Factory.button({ Name = "SelectStep", Size = UDim2.new(1, 0, 0, STEP_ROW), Parent = root })
	-- Same rank bead as PrioritySelector: a faint tint of the text colour, solid accent while its editor is open.
	-- The rail stops short of it (see _layoutRail), so the bead can stay translucent on glass.
	local node = Factory.new("Frame", { Name = "Node", Position = UDim2.fromOffset(8, (STEP_ROW - 22) // 2),
		Size = UDim2.fromOffset(22, 22), BackgroundTransparency = 1, Parent = select })
	local tint = Factory.new("Frame", { Name = "Tint", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 0.9,
		Parent = node, Theme = { BackgroundColor3 = "TextPrimary" } }, { Factory.round() })
	local order = text(node, { Typography = "SectionHeader", TextXAlignment = Enum.TextXAlignment.Center, Size = UDim2.fromScale(1, 1),
		TextTruncate = Enum.TextTruncate.None, Theme = { TextColor3 = "TextSecondary" } })
	local icon = thumbnail(select, 30, cleanup)
	icon.Instance.Position = UDim2.fromOffset(38, (STEP_ROW - 30) // 2)
	-- The name and its Off / Missing unit tag share one line, so the tag reads as part of the step it marks.
	local title = Factory.new("Frame", { Name = "Title", Position = UDim2.fromOffset(TEXT_X, 7),
		Size = UDim2.new(1, -TEXT_X - ROW_RESERVE, 0, 18), BackgroundTransparency = 1, Parent = select },
		{ Factory.list(6, true) })
	local name = Factory.text({ Typography = "Section", Size = UDim2.fromOffset(0, 18), AutomaticSize = Enum.AutomaticSize.X,
		LayoutOrder = 1, Parent = title }, { Factory.new("UIFlexItem", { FlexMode = Enum.UIFlexMode.Shrink }) })
	local detail = text(select, { Typography = "Description", Position = UDim2.fromOffset(TEXT_X, 25),
		Size = UDim2.new(1, -TEXT_X - ROW_RESERVE, 0, 16), Theme = { TextColor3 = "TextSecondary" } })
	local controls = Factory.new("Frame", { Name = "Controls", AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -4, 0, STEP_ROW // 2), Size = UDim2.fromOffset(0, LINE), AutomaticSize = Enum.AutomaticSize.X,
		BackgroundTransparency = 1, Parent = root }, { Factory.list(0, true) })
	local row = { id = id, root = root, cleanup = cleanup, select = select, node = node, tint = tint, order = order, icon = icon,
		title = title, name = name, detail = detail, controls = controls, state = "Idle", y = 0 }
	cleanup:connect(select.Activated, self:_action(function()
		self:_selectStep(if self.selectedStep == id then nil else id)
	end))
	Interact.watch(select, function(state, animate)
		row.state = state
		self:_paintRow(row, animate)
	end, cleanup)
	-- The row frame spans the reorder buttons too, so the pointer reaching them keeps the row hovered.
	cleanup:connect(root.MouseEnter, function() self:_hoverRow(row) end)
	cleanup:connect(root.MouseLeave, function()
		if self.hoveredRow == row then self:_hoverRow(nil) end
	end)
	local function move(delta)
		return self:_action(function()
			local _, index = self.steps:Find(id)
			self:MoveStep(id, math.clamp(index + delta, 1, #self.steps.records))
		end)
	end
	-- Shown on the hovered or open row (always by touch, see _paintReorder); _renderQueue fades the one that has
	-- nowhere to go. The ⋯ menu stays on every row.
	row.up = Display.iconButton("chevron-small-up", LINE)
	row.down = Display.iconButton("chevron-small-down", LINE)
	row.more = Display.iconButton("three-dots-horizontal", LINE)
	for i, spec in { { row.up, "MoveUp", move(-1) }, { row.down, "MoveDown", move(1) } } do
		spec[1].Name, spec[1].LayoutOrder, spec[1].Parent = spec[2], i, controls
		cleanup:connect(spec[1].Activated, spec[3])
	end
	row.more.Name, row.more.LayoutOrder, row.more.Parent = "More", 3, controls
	cleanup:connect(row.more.Activated, function()
		local step = self.steps:Find(id)
		if not step then return end
		self:_menu(row.more, {
			{ Name = "Edit", Text = if self.selectedStep == id then "Close editor" else "Edit step",
				Callback = function() self:_selectStep(if self.selectedStep == id then nil else id) end },
			{ Name = "Enable", Text = if step.Enabled then "Turn off" else "Turn on",
				Callback = function() self:UpdateStep(id, { Enabled = not step.Enabled }) end },
			{ Divider = true },
			{ Name = "Remove", Text = "Remove step", Danger = true, Callback = function() self:RemoveStep(id) end },
		})
	end)
	return row
end

-- Inline step editor; every change applies to the step immediately.
function AutoPlay:_rowEditor(row)
	if row.editor then return row.editor end
	local id = row.id
	local body = Factory.new("Frame", { Name = "StepEditor", Position = UDim2.fromOffset(38, STEP_ROW),
		Size = UDim2.new(1, -46, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1,
		Parent = row.root }, { Factory.list(8), Factory.padding(0, 0, 10, 0) })
	local editor = { body = body }
	local function update(fields) self:_action(function() self:UpdateStep(id, fields) end)() end
	local first = line(body, "ActionRow", 1)
	editor.action = segmented(first, function(action)
		editor.amount:SetPrefix(if action == "Place" then "×" else "Lv")
		update({ Action = action, Count = editor.amount.value, TargetLevel = editor.amount.value })
	end)
	editor.amount = stepper(first, row.cleanup, function(value)
		update(if editor.action.value == "Place" then { Count = value } else { TargetLevel = value })
	end)
	editor.amount.Instance.AnchorPoint, editor.amount.Instance.Position = Vector2.new(1, 0), UDim2.fromScale(1, 0)
	local options = optionFields(body, row.cleanup, 2)
	editor.delay, editor.slot, editor.condition = options.delay, options.slot, options.condition
	row.cleanup:connect(editor.delay.FocusLost, function()
		local ok, delay = pcall(readDelay, editor.delay)
		if ok then
			update({ Delay = delay })
		else
			-- The stored delay goes back in the field; the red outline marks where the entry was refused.
			self:_notice("Delay must be 0 or more seconds", "Danger")
			self:_syncRowEditor(row)
			options.rejectDelay(true)
		end
	end)
	row.cleanup:connect(editor.slot.FocusLost, function() update({ TargetSlot = Util.trim(editor.slot.Text) }) end)
	row.cleanup:connect(editor.condition.FocusLost, function() update({ Condition = Util.trim(editor.condition.Text) }) end)
	editor.variantRow = line(body, "VariantRow", 3)
	editor.variant = self:_variantPicker(editor.variantRow, 1, function(variant)
		if editor.syncing then return end
		update({ VariantId = variant })
	end, row.cleanup)
	row.editor = editor
	return editor
end

function AutoPlay:_syncRowEditor(row)
	local editor, step = row.editor, self.steps:Find(row.id)
	if not editor or not step then return end
	local unit = self.catalog:Get(step.UnitId)
	editor.syncing = true
	editor.action:Set(step.Action)
	editor.amount.max = math.max(MAX_AMOUNT, step.Count or 1, step.TargetLevel or 1)
	editor.amount.prefix = if step.Action == "Place" then "×" else "Lv"
	editor.amount:Set(if step.Action == "Place" then step.Count else step.TargetLevel)
	if not editor.delay:IsFocused() then editor.delay.Text = if step.Delay > 0 then tostring(step.Delay) else "" end
	if not editor.slot:IsFocused() then editor.slot.Text = step.TargetSlot or "" end
	if not editor.condition:IsFocused() then editor.condition.Text = step.Condition or "" end
	local variants = { { Value = "", Label = "Base" } }
	for _, variant in if unit then unit.Variants else {} do table.insert(variants, { Value = variant.VariantId, Label = variant.Name }) end
	editor.variant:SetOptions(variants, true)
	editor.variant:SetValue(step.VariantId or "")
	editor.variantRow.Visible = #variants > 1
	editor.syncing = false
	row.editorHeight = LINE + 8 + OPTIONS + (if editor.variantRow.Visible then 8 + LINE else 0) + 10
end

function AutoPlay:_selectStep(id)
	local step = self.steps:Find(id)
	self.selectedStep = if step then id else nil
	local row = self.rows[self.selectedStep]
	if row then
		self:_rowEditor(row)
		self:_syncRowEditor(row)
	end
	self:_layoutQueue(self.ready)
	self:_paintSelection(self.ready)
	-- An open step editor makes the queue taller; the panes grow with it while there is room.
	self:_fit(self.ready)
end

-- moved: the step that was just reordered. Every row then eases to its new place and the moved one is marked.
function AutoPlay:_layoutQueue(animate, moved)
	local y, centres = 4, {}
	local duration = motion(animate, if moved then "Reorder" else "Expand")
	for _, step in self.steps.records do
		local row = self.rows[step.StepId]
		if not row then continue end
		local open = step.StepId == self.selectedStep
		local height = STEP_ROW + (if open then row.editorHeight or 0 else 0)
		if row.fresh and animate then
			row.root.Position = UDim2.fromOffset(30, y)
			row.root.Size = UDim2.new(1, -12, 0, height)
		end
		local tween = Animations.tween(row.root, { Position = UDim2.fromOffset(6, y), Size = UDim2.new(1, -12, 0, height) }, duration)
		row.y = y
		local travelling = step.StepId == moved
		if travelling and tween then
			-- The moved row passes over the ones it trades places with. A later move cancels this tween, and
			-- only the newest trip may drop the row back.
			local trip = (row.trip or 0) + 1
			row.trip = trip
			row.root.ZIndex = 2
			tween.Completed:Once(function()
				if row.trip == trip then row.root.ZIndex = 1 end
			end)
		end
		if row.fresh or travelling then
			row.fresh = nil
			self:_flash(row, animate)
		end
		table.insert(centres, y + STEP_ROW // 2)
		y += height + 4
	end
	self.queueHeight = y
	self.queue.CanvasSize = UDim2.fromOffset(0, y)
	self:_layoutRail(centres, duration)
end

-- One segment per gap between consecutive nodes, stopping short of each node. They travel with the rows.
function AutoPlay:_layoutRail(centres, duration)
	local segments = self.railSegments
	for i = 1, #centres - 1 do
		local top = centres[i] + RAIL_GAP
		local goal = { Position = UDim2.fromOffset(NODE_X, top), Size = UDim2.fromOffset(1, math.max(0, centres[i + 1] - RAIL_GAP - top)) }
		local segment = segments[i]
		if not segment then
			segment = Factory.new("Frame", { Name = `Segment{i}`, Position = goal.Position, Size = goal.Size,
				BackgroundTransparency = 0.3, Parent = self.rail, Theme = { BackgroundColor3 = "Border" } })
			segments[i] = segment
		elseif not segment.Visible then
			segment.Position, segment.Size = goal.Position, goal.Size
		end
		segment.Visible = true
		Animations.tween(segment, goal, duration)
	end
	for i = math.max(1, #centres), #segments do
		segments[i].Visible = false
	end
end

-- New and moved steps get a brief accent wash so the eye finds them, and the list scrolls to keep them in view.
function AutoPlay:_flash(row, animate)
	if not animate or Animations.reducedMotion then return end
	-- A second wash cancels the first one's tween; only the newest hands the row back to its usual paint.
	local wash = (row.flashing or 0) + 1
	row.flashing = wash
	Theme.bind(row.root, { BackgroundColor3 = "Accent" })
	row.root.BackgroundTransparency = 0.8
	local tween = Animations.tween(row.root, { BackgroundTransparency = 1 }, motion(true, "Reorder") * 2, Enum.EasingStyle.Quad)
	local function done()
		if row.flashing ~= wash then return end
		row.flashing = nil
		if self.rows[row.id] == row then self:_paintRow(row, true) end
	end
	if tween then tween.Completed:Once(done) else done() end
	local canvas = self.queue
	local window = canvas.AbsoluteWindowSize.Y / self.ctx.scale()
	local top = canvas.CanvasPosition.Y
	if row.y + STEP_ROW > top + window then
		Animations.tween(canvas, { CanvasPosition = Vector2.new(0, row.y + STEP_ROW - window + 8) }, Theme.Motion.Expand)
	elseif row.y < top then
		Animations.tween(canvas, { CanvasPosition = Vector2.new(0, math.max(0, row.y - 8)) }, Theme.Motion.Expand)
	end
end

function AutoPlay:_dropRow(row, animate)
	if self.hoveredRow == row then self.hoveredRow = nil end
	local index = table.find(self.queueCleanup.tasks, row.cleanup)
	if index then table.remove(self.queueCleanup.tasks, index) end
	local tween = Animations.tween(row.root, { Position = UDim2.fromOffset(40, row.y), Size = UDim2.new(1, -12, 0, 0) },
		motion(animate, "Expand"))
	if tween then
		tween.Completed:Once(function() row.cleanup:clean() end)
	else
		row.cleanup:clean()
	end
end

function AutoPlay:_renderQueue()
	local live = {}
	local total = #self.steps.records
	for index, step in self.steps.records do
		local id = step.StepId
		live[id] = true
		local row = self.rows[id]
		if not row then
			row = self:_queueRow(id)
			row.fresh = id == self.freshStep
			self.rows[id] = row
		end
		local unit = self.catalog:Get(step.UnitId)
		row.order.Text = tostring(index)
		row.name.Text = if unit then unit.Name else step.UnitId
		Theme.bind(row.name, { TextColor3 = if step.Enabled then "TextPrimary" else "TextMuted" })
		row.icon:Set(self.catalog:Image(step.UnitId, step.VariantId))
		-- A step that is off recedes as a whole: neutral frame, faded art and quiet text, not just a tag.
		row.icon:SetRarity(if unit and step.Enabled then rarityToken(unit.Rarity) else nil)
		row.icon:SetDimmed(not step.Enabled)
		row.detail.Text = summary(step)
		Theme.bind(row.detail, { TextColor3 = if step.Enabled then "TextSecondary" else "TextMuted" })
		local status = if not unit then "Missing unit" elseif not step.Enabled then "Off" else nil
		if row.statusText ~= status then
			if row.badge then row.badge:Destroy(); row.badge = nil end
			if status then
				row.badge = Display.badge(status, if unit then nil else "Warning")
				row.badge.Size = UDim2.fromOffset(0, 18)
				row.badge.LayoutOrder = 2
				row.badge.Parent = row.title
			end
			row.statusText = status
		end
		row.up.Interactable, row.down.Interactable = index > 1, index < total
		if id == self.selectedStep then self:_syncRowEditor(row) end
	end
	for id, row in self.rows do
		if not live[id] then
			self.rows[id] = nil
			self:_dropRow(row, self.ready)
		end
	end
	local moved = self.movedStep
	self.freshStep, self.movedStep = nil, nil
	self.queueCount.Text = plural(total, "step")
	self.queueEmpty.Visible = total == 0
	self:_showUndo(self.steps.removed ~= nil, self.ready)
	if self.selectedStep and not self.steps:Find(self.selectedStep) then self.selectedStep = nil end
	self:_layoutQueue(self.ready, moved)
	self:_paintSelection(false)
	-- Pane heights follow the content in both layouts.
	self:_fit(self.ready)
end

function AutoPlay:_renderPresets()
	local names = {}
	for name in self.presets do table.insert(names, name) end
	table.sort(names)
	self.preset:SetOptions(names, true)
	self:_presetLabel()
end

-- Side by side (44/56) fills the visible page height; stacked below STACK_BELOW. Real sizes only, no nested UIScale.
function AutoPlay:_fit(animate)
	if not self.queue or not self.addComposer then return end
	local scale = self.ctx.scale()
	local displayed = self.panels.AbsoluteSize.X
	local width = math.floor(displayed / scale)
	if width <= 0 then return end
	self.lastWidth = displayed
	local stacked = width < STACK_BELOW or displayed < STACK_DISPLAYED
	self.stacked = stacked
	self:_placeNotice()
	local leftWidth = if stacked then width else math.floor((width - GAP) * 0.44)
	local rightWidth = if stacked then width else width - leftWidth - GAP
	local composer = self.addComposer
	local dock = self:_dockHeight()
	local leftHeight, rightHeight
	if stacked then
		local shown = self.visibleUnits or 0
		local list = if shown == 0 then EMPTY else math.min(shown, 4) * (UNIT_ROW + 2)
		leftHeight = LIST_TOP + list + 4 + dock
		rightHeight = QUEUE_TOP + math.clamp(self.queueHeight or 0, 120, 6 * (STEP_ROW + 4)) + PAD
	else
		local available = 0
		if self.viewport then
			available = math.floor(self.viewport.AbsoluteWindowSize.Y / scale) - TOOLBAR - 10 - 20 - 4
		end
		-- As tall as the taller pane's content, up to the visible page height; past that the lists scroll.
		-- Short lists then end with their content instead of leaving an empty slab under it.
		local shown = self.visibleUnits or 0
		local list = if shown == 0 then EMPTY else shown * (UNIT_ROW + 2) - 2
		local need = math.max(LIST_TOP + list + 4 + dock, QUEUE_TOP + (self.queueHeight or 0) + PAD)
		leftHeight = math.max(MIN_PANE, math.min(need, available))
		rightHeight = leftHeight
		-- Past this the composer's fields scroll instead of squeezing the unit list.
		dock = math.min(dock, leftHeight - LIST_TOP - 4 - LIST_MIN)
	end
	local fields = self:_fieldsHeight()
	composer.body.CanvasSize = UDim2.fromOffset(0, fields + INSET * 2)
	composer.overflow = if composer.unitId then math.max(0, fields - (dock - DOCK_CHROME)) else 0
	local duration = motion(animate, "Expand")
	Animations.tween(self.left, { Size = UDim2.fromOffset(leftWidth, leftHeight) }, duration)
	Animations.tween(self.right, { Size = UDim2.fromOffset(rightWidth, rightHeight),
		Position = if stacked then UDim2.fromOffset(0, leftHeight + GAP) else UDim2.fromOffset(leftWidth + GAP, 0) }, duration)
	self.panels.Size = UDim2.new(1, 0, 0, if stacked then leftHeight + GAP + rightHeight else leftHeight)
	Animations.tween(composer.root, { Size = UDim2.new(1, 0, 0, dock) }, duration)
	Animations.tween(self.library, { Size = UDim2.new(1, -12, 0, math.max(UNIT_ROW, leftHeight - LIST_TOP - dock - 4)) }, duration)
	self.queue.Size = UDim2.new(1, 0, 0, math.max(STEP_ROW, rightHeight - QUEUE_TOP - 4))
end

function AutoPlay:_publish(reason)
	self.publishing = true
	self.ctx.store:set(self.id, { Steps = self.steps:GetSteps(), Presets = self.presets })
	self.publishing = false
	Util.safeCall(self.options.Callback, self:GetSteps(), reason)
end

function AutoPlay:GetValue()
	return Steps.normalizeState(self.ctx.store:get(self.id))
end

function AutoPlay:SetValue(value)
	self.ctx.store:set(self.id, value)
	Util.safeCall(self.options.Callback, self:GetSteps(), "Import")
end

function AutoPlay:GetSteps() return self.steps:GetSteps() end
function AutoPlay:SetSteps(records) self.steps:SetSteps(records); self:_publish("Reset") end

function AutoPlay:AddStep(fields)
	assert(type(fields) == "table" and self.catalog:Get(fields.UnitId), "Select an available unit")
	local id = self.steps:Add(fields)
	self.freshStep = id
	self:_publish("Add")
	return id
end

function AutoPlay:UpdateStep(id, fields)
	self.steps:Update(id, fields)
	self:_publish("Update")
end

function AutoPlay:MoveStep(id, target)
	self.steps:Move(id, target)
	self.movedStep = id
	self:_publish("Move")
end
function AutoPlay:RemoveStep(id) self.steps:Remove(id); self:_publish("Remove") end
function AutoPlay:Undo()
	if not self.steps:Undo() then return false end
	self:_publish("Undo")
	return true
end

function AutoPlay:SavePreset(name)
	assert(type(name) == "string" and name:match("%S"), "Enter a preset name")
	self.presets = table.clone(self.presets)
	self.presets[name] = self:GetSteps()
	self:_publish("SavePreset")
	self:_showPreset(name)
end

function AutoPlay:LoadPreset(name)
	assert(self.presets[name], "Choose a saved preset")
	self.steps:SetSteps(self.presets[name])
	self:_publish("LoadPreset")
	self:_selectStep(nil)
	self:_showPreset(name)
end

function AutoPlay:SetCatalog(records)
	self.catalog = Catalog.new(records)
	self:_setLoading(false)
	self:_renderCatalog()
	self:_showComposer(self.addComposer, self.selectedUnit)
	self:_selectStep(self.selectedStep)
	self:_renderQueue()
end

return AutoPlay
