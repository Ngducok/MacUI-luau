-- MacUI full demo (bundled) | https://github.com/Ngducok/MacUI-luau
local buildDemo = (function()
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local UI = (function()
-- MacUI | https://github.com/Ngducok/MacUI-luau
local nodes = { [""] = { Name = "MacUI" } }
for _, path in { "Components", "Core", "Data", "Overlays", "Window", "Components/AnimatedImage", "Components/AutoPlayFeature", "Components/Button", "Components/ButtonRow", "Components/Card", "Components/ColorPicker", "Components/Control", "Components/Display", "Components/Dropdown", "Components/Input", "Components/Keybind", "Components/Primitives", "Components/PrioritySelector", "Components/Segmented", "Components/Slider", "Components/Stepper", "Components/Toggle", "Components/UpdateLog", "Core/Animations", "Core/Blur", "Core/Cleanup", "Core/Factory", "Core/Icons", "Core/Input", "Core/Interact", "Core/Registry", "Core/Shadow", "Core/Store", "Core/Theme", "Core/Util", "Data/UpdateLogs", "Overlays/CommandPalette", "Overlays/Dialog", "Overlays/Notifications", "Overlays/PopupManager", "Window/Account", "Window/DragResize", "Window/MobileLauncher", "Window/Page", "Window/Section", "Window/Sidebar", "Window/Window", "Components/AutoPlayFeature/StepStore", "Components/AutoPlayFeature/UnitCatalogStore" } do
    local parent, name = string.match(path, "^(.*)/([^/]+)$")
    if not name then parent, name = "", path end
    local node = { Name = name, Parent = nodes[parent] }
    nodes[path] = node
    node.Parent[name] = node
end
local loaders, cache, loading = {}, {}, {}

-- Components/AnimatedImage
loaders[nodes["Components/AnimatedImage"]] = function(script, require)
local RunService = game:GetService("RunService")

local Factory = require(script.Parent.Parent.Core.Factory)
local Animations = require(script.Parent.Parent.Core.Animations)

local AnimatedImage = {}
AnimatedImage.__index = AnimatedImage

local active = {}
local heartbeat
local clock = 0

local function onScreen(inst: GuiObject): boolean
	local node: Instance? = inst
	while node and not node:IsA("LayerCollector") do
		if node:IsA("GuiObject") and not node.Visible then
			return false
		end
		node = node.Parent
	end
	return node ~= nil and (node :: any).Enabled ~= false
end

local function step(dt: number)
	clock += dt
	for anim in active do
		if clock < anim.nextCheck then
			continue
		end
		anim.nextCheck = clock + 1 / anim.fps
		if anim.paused or Animations.reducedMotion or not onScreen(anim.Instance) then
			continue
		end
		anim:_advance()
	end
end

local function track(anim)
	active[anim] = true
	if not heartbeat then
		heartbeat = RunService.Heartbeat:Connect(step)
	end
end

local function untrack(anim)
	active[anim] = nil
	if heartbeat and next(active) == nil then
		heartbeat:Disconnect()
		heartbeat = nil
	end
end

export type Options = {
	Image: string,
	FrameSize: Vector2,
	Columns: number,
	Frames: number,
	FPS: number?,
	Loop: boolean?,
	Autoplay: boolean?,
	Speed: number?,
	Size: UDim2?,
}

function AnimatedImage.new(options: Options)
	assert(options.Image, "AnimatedImage needs Image")
	assert(options.FrameSize and options.Columns and options.Frames, "AnimatedImage needs FrameSize, Columns and Frames")

	local self = setmetatable({
		frame = 0,
		frames = options.Frames,
		columns = options.Columns,
		frameSize = options.FrameSize,
		baseFps = options.FPS or 12,
		speed = options.Speed or 1,
		loop = options.Loop ~= false,
		paused = options.Autoplay == false,
		nextCheck = 0,
	}, AnimatedImage)
	self.fps = math.max(1, self.baseFps * self.speed)

	self.Instance = Factory.new("ImageLabel", {
		Size = options.Size or UDim2.fromOffset(options.FrameSize.X, options.FrameSize.Y),
		BackgroundTransparency = 1,
		Image = options.Image,
		ImageRectSize = options.FrameSize,
		ScaleType = Enum.ScaleType.Fit,
	})
	self:_render()
	track(self)
	return self
end

function AnimatedImage:_render()
	local col = self.frame % self.columns
	local row = self.frame // self.columns
	self.Instance.ImageRectOffset = Vector2.new(col * self.frameSize.X, row * self.frameSize.Y)
end

function AnimatedImage:_advance()
	local nextFrame = self.frame + 1
	if nextFrame >= self.frames then
		if not self.loop then
			self.paused = true
			return
		end
		nextFrame = 0
	end
	self.frame = nextFrame
	self:_render()
end

function AnimatedImage:Play()
	if not self.loop and self.frame >= self.frames - 1 then
		self.frame = 0
		self:_render()
	end
	self.paused = false
end

function AnimatedImage:Pause()
	self.paused = true
end

function AnimatedImage:SetFrame(index: number)
	self.frame = math.clamp(index, 0, self.frames - 1)
	self:_render()
end

function AnimatedImage:SetSpeed(speed: number)
	self.speed = speed
	self.fps = math.max(1, self.baseFps * speed)
end

function AnimatedImage:IsPlaying(): boolean
	return not self.paused
end

function AnimatedImage:Destroy()
	untrack(self)
	self.Instance:Destroy()
end

function AnimatedImage.activeCount(): number
	local count = 0
	for _ in active do
		count += 1
	end
	return count
end

return AnimatedImage

end

-- Components/AutoPlayFeature/StepStore
loaders[nodes["Components/AutoPlayFeature/StepStore"]] = function(script, require)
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

end

-- Components/AutoPlayFeature/UnitCatalogStore
loaders[nodes["Components/AutoPlayFeature/UnitCatalogStore"]] = function(script, require)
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

end

-- Components/AutoPlayFeature
loaders[nodes["Components/AutoPlayFeature"]] = function(script, require)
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

end

-- Components/Button
loaders[nodes["Components/Button"]] = function(script, require)
local Core = script.Parent.Parent.Core
local Factory = require(Core.Factory)
local Icons = require(Core.Icons)
local Interact = require(Core.Interact)
local Util = require(Core.Util)
local Control = require(script.Parent.Control)

local HEIGHT = 28

-- Primary: the one action a screen is for. Secondary: everything else. Ghost: low-emphasis (Cancel).
-- Destructive: a quiet in-list warning. Danger: a filled, final confirmation.
local VARIANTS = {
	Primary = { looks = Interact.Looks.Accent, text = "OnAccent" },
	Secondary = { looks = Interact.Looks.Control, text = "TextPrimary" },
	Ghost = { looks = Interact.Looks.Quiet, text = "TextPrimary" },
	Destructive = { looks = Interact.Looks.Control, text = "Danger" },
	Danger = { looks = Interact.Looks.Danger, text = "OnDanger" },
}

local Button = Control.extend("Button")
Button.dimsWhenDisabled = true
Button.Variants = VARIANTS

-- Plain styled button, usable anywhere (dialogs, headers, inputs).
-- Set button.Interactable = false to disable it; the fill and label fade on their own.
function Button.make(options: { [string]: any }): TextButton
	local variant = VARIANTS[options.Variant or "Secondary"] or VARIANTS.Secondary
	local height = options.Height or HEIGHT

	local button = Factory.button({
		Name = options.Text or "Button",
		Size = UDim2.fromOffset(options.Width or 0, height),
		AutomaticSize = if options.Width then Enum.AutomaticSize.None else Enum.AutomaticSize.X,
		BackgroundTransparency = variant.looks.Idle[2] or 0,
		LayoutOrder = options.LayoutOrder or 0,
		Theme = { BackgroundColor3 = variant.looks.Idle[1] },
	}, {
		Factory.corner("MD"),
		Factory.padding(0, if options.Text then 12 else 6),
		Factory.list(6, true, { HorizontalAlignment = Enum.HorizontalAlignment.Center }),
	})

	local icon
	if options.Icon then
		icon = Icons.create({ Icon = options.Icon, Color = variant.text }, 16, { LayoutOrder = 1, Parent = button })
	end
	local label
	if options.Text then
		label = Factory.text({
			Name = "Label",
			Text = options.Text,
			AutomaticSize = Enum.AutomaticSize.X,
			Size = UDim2.fromOffset(0, height),
			TextTruncate = if options.Width then Enum.TextTruncate.AtEnd else Enum.TextTruncate.None,
			LayoutOrder = 2,
			Parent = button,
			Theme = { TextColor3 = variant.text },
		}, { Factory.new("UIFlexItem", { FlexMode = Enum.UIFlexMode.Shrink }) })
	end

	Interact.fill(button, variant.looks)
	Interact.press(button, 0.97)
	Interact.watch(button, function(state, animate)
		local token = if state == "Disabled" then "TextDisabled" else variant.text
		if label then
			Interact.recolor(label, { TextColor3 = token }, if animate then Interact.duration(state) else nil)
		end
		if icon and animate then
			Icons.tint(icon, token)
		end
	end)

	if options.Callback then
		button.Activated:Connect(function()
			Util.safeCall(options.Callback)
		end)
	end
	return button, label
end

function Button.new(ctx, parent, options)
	local self = setmetatable(Control.new(ctx, parent, {
		Id = options.Id,
		Title = options.Label,
		Description = options.Description,
		LayoutOrder = options.LayoutOrder,
	}), Button)
	self.options = options
	self.Instance:SetAttribute("NoWindowDrag", true)

	local button, label = Button.make({
		Text = options.Title or "Button",
		Icon = options.Icon,
		Variant = options.Variant,
	})
	button.Parent = self.widget
	self.button, self.label = button, label

	if options.Label == nil then
		self.widget.Size = UDim2.fromScale(1, 0)
		self.widget:FindFirstChildOfClass("UIListLayout").HorizontalAlignment =
			if options.Align == "Right" then Enum.HorizontalAlignment.Right else Enum.HorizontalAlignment.Left
	end

	self.cleanup:connect(button.Activated, function()
		if not self.disabled then
			Util.safeCall(options.Callback)
		end
	end)

	self:register("button")
	return self
end

function Button:searchTitle(): string
	local options, ctx = self.options, self.ctx
	local title = options.Label or options.Title or "Action"
	return options.SearchTitle or (if ctx.cardTitle then `{ctx.cardTitle}: {title}` else title)
end

function Button:register()
	local options = self.options
	if options.Searchable == false then
		return
	end
	local title = options.Label or options.Title
	if (title == nil or string.lower(title) == "open" or string.lower(title) == "button") and not options.SearchTitle and options.Searchable ~= true then
		return
	end
	local ctx = self.ctx
	self.registryKey = options._SearchId or `{ctx.searchId}/control:{options.Id or options.LayoutOrder or title}`
	self.cleanup:add(ctx.registry:add({
		id = self.registryKey,
		kind = "control",
		title = self:searchTitle(),
		subtitle = ctx.searchPath,
		keywords = `button {options.Keywords or ""}`,
		aliases = options.Aliases,
		icon = options.Icon or "cursor",
		activate = function()
			if ctx.locate then
				ctx.locate(self.Instance)
			end
		end,
		visible = function()
			return self.visible
		end,
	}))
end

function Button:SetText(text: string)
	self.options.Label = text
	if self.registryKey then
		self.ctx.registry:update(self.registryKey, { title = self:searchTitle() })
	end
	if self.label then
		self.label.Text = text
	end
end

function Button:GetValue()
	return nil
end

function Button:SetValue() end

return Button

end

-- Components/ButtonRow
loaders[nodes["Components/ButtonRow"]] = function(script, require)
local Core = script.Parent.Parent.Core
local Factory = require(Core.Factory)
local Util = require(Core.Util)
local Control = require(script.Parent.Control)
local Button = require(script.Parent.Button)
local Display = require(script.Parent.Display)

local LINE_GAP = 6

-- Several related actions on one line instead of one row each. Buttons wrap when the card gets narrow.
local ButtonRow = Control.extend("ButtonRow")
ButtonRow.dimsWhenDisabled = true

export type Options = {
	Id: string?,
	Label: string?,
	Description: string?,
	Align: ("Left" | "Right")?,
	Buttons: { { Title: string, Icon: string?, Variant: string?, Tooltip: string?, Callback: (() -> ())? } },
}

function ButtonRow.new(ctx, parent, options)
	assert(type(options.Buttons) == "table", "ButtonRow needs a Buttons list")
	local self = setmetatable(Control.new(ctx, parent, {
		Id = options.Id,
		Title = options.Label,
		Description = options.Description,
		LayoutOrder = options.LayoutOrder,
	}, true), ButtonRow)
	self.options = options
	self.buttons = {}
	self.Instance:SetAttribute("NoWindowDrag", true)

	local layout = self.widget:FindFirstChildOfClass("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Horizontal
	layout.HorizontalAlignment = if options.Align == "Right" then Enum.HorizontalAlignment.Right else Enum.HorizontalAlignment.Left
	layout.VerticalAlignment = Enum.VerticalAlignment.Top
	layout.Padding = UDim.new(0, 8)
	layout.Wraps = true

	for index, spec in options.Buttons do
		-- The slot is taller than its button so wrapped lines keep a gap between them.
		local slot = Factory.new("Frame", {
			Name = spec.Title or "Button",
			Size = UDim2.fromOffset(0, 28 + LINE_GAP),
			AutomaticSize = Enum.AutomaticSize.X,
			BackgroundTransparency = 1,
			LayoutOrder = index,
			Parent = self.widget,
		})
		local button = Button.make({ Text = spec.Title, Icon = spec.Icon, Variant = spec.Variant })
		button.Parent = slot
		self.cleanup:connect(button.Activated, function()
			if not self.disabled then
				Util.safeCall(spec.Callback)
			end
		end)
		if spec.Tooltip then
			self.cleanup:add(Display.tooltip(ctx.popups, button, spec.Tooltip))
		end
		self.buttons[index] = button
	end

	return self
end

function ButtonRow:GetButton(index: number): TextButton?
	return self.buttons[index]
end

function ButtonRow:GetValue()
	return nil
end

function ButtonRow:SetValue() end

return ButtonRow

end

-- Components/Card
loaders[nodes["Components/Card"]] = function(script, require)
local Core = script.Parent.Parent.Core
local Overlays = script.Parent.Parent.Overlays
local Theme = require(Core.Theme)
local Factory = require(Core.Factory)
local Animations = require(Core.Animations)
local Cleanup = require(Core.Cleanup)
local Icons = require(Core.Icons)
local Interact = require(Core.Interact)
local Util = require(Core.Util)
local PopupManager = require(Overlays.PopupManager)
local Components = script.Parent
local Toggle = require(Components.Toggle)
local Display = require(Components.Display)
local AnimatedImage = require(Components.AnimatedImage)

local CONTROLS = {
	Toggle = require(Components.Toggle),
	Slider = require(Components.Slider),
	Stepper = require(Components.Stepper),
	Segmented = require(Components.Segmented),
	Dropdown = require(Components.Dropdown),
	PrioritySelector = require(Components.PrioritySelector),
	UpdateLog = require(Components.UpdateLog),
	AutoPlay = require(Components.AutoPlayFeature),
	Button = require(Components.Button),
	Input = require(Components.Input),
	Keybind = require(Components.Keybind),
	ColorPicker = require(Components.ColorPicker),
	Label = Display.Label,
	Paragraph = Display.Paragraph,
	Divider = Display.Divider,
	Status = Display.Status,
	Progress = Display.Progress,
	Image = Display.Image,
}

local PAD_X = 14
local ICON = 20

local Card = {}
Card.__index = Card

export type Options = {
	Id: string?,
	Title: string,
	Description: string?,
	Icon: any?,
	AnimatedIcon: { [string]: any }?,
	Badge: string?,
	BadgeKind: string?,
	Collapsible: boolean?,
	DefaultExpanded: boolean?,
	Toggle: boolean?,
	Default: boolean?,
	Callback: ((boolean) -> ())?,
	Keywords: string?,
	Aliases: (string | { string })?,
	Searchable: boolean?,
	NavigateTo: string?,
	Popover: PopupManager.Policy?,
	Layout: "CompactGrid"?,
	Columns: ("Auto" | number)?,
	UniqueChoices: boolean?,
	Responsive: boolean?,
}

function Card.new(section, options: Options)
	assert(options.NavigateTo == nil or type(options.NavigateTo) == "string", "NavigateTo must be a page ID")
	assert(options.Popover == nil or type(options.Popover) == "table", "Popover must be a table")
	assert(options.Layout == nil or options.Layout == "CompactGrid", "Card.Layout must be CompactGrid")
	assert(options.Columns == nil or options.Columns == "Auto" or options.Columns == 1 or options.Columns == 2 or options.Columns == 3, "Columns must be Auto, 1, 2 or 3")
	assert(options.UniqueChoices == nil or type(options.UniqueChoices) == "boolean", "UniqueChoices must be a boolean")
	assert(options.Responsive == nil or type(options.Responsive) == "boolean", "Responsive must be a boolean")
	local ctx = section.ctx
	if options.Id then
		for _, existing in section.cards or {} do
			assert(existing.options.Id ~= options.Id, `Card id "{options.Id}" already exists in this section`)
		end
	end
	local grid = section.grid
	local glass = grid and ctx.glass == true
	local self = setmetatable({
		section = section,
		options = options,
		cleanup = Cleanup.new(),
		controls = {},
		count = 0,
		visible = true,
		disabled = false,
		grid = grid,
		-- A grid tile is its own surface: frosted glass on an Acrylic window, otherwise solid.
		tileAlpha = if glass then Theme.Glass.Tile else 0.04,
		compactDropdowns = options.Layout == "CompactGrid",
		collapsible = options.Collapsible == true or grid,
	}, Card)
	self.expanded = self.collapsible and not grid and options.DefaultExpanded == true or not self.collapsible

	-- Search hits on a control expand its card before scrolling to it.
	self.ctx = setmetatable({
		searchId = `{ctx.searchId}/card:{options.Id or section.order + 1}`,
		searchPath = `{ctx.searchPath} › {options.Title}`,
		cardTitle = options.Title,
		locate = function(target: GuiObject, after: (() -> ())?)
			if grid then
				ctx.locate(self.Instance, function()
					self:SetExpanded(true)
					if after then
						after()
					end
				end)
				return
			end
			if self.collapsible and not self.expanded then
				self:SetExpanded(true, true)
			end
			ctx.locate(target, after)
		end,
	}, { __index = ctx })

	section.order += 1
	self.Instance = self.cleanup:add(Factory.new("Frame", {
		Name = options.Id or options.Title,
		Size = UDim2.fromScale(1, 0),
		AutomaticSize = if grid then Enum.AutomaticSize.None else Enum.AutomaticSize.Y,
		BackgroundTransparency = if grid then self.tileAlpha else 1,
		LayoutOrder = section.order,
		ClipsDescendants = grid,
		Parent = section.container,
		Theme = { BackgroundColor3 = "Surface" },
	}, {
		Factory.list(0, false, { HorizontalAlignment = Enum.HorizontalAlignment.Center }),
		if grid then Factory.corner(Theme.get("RadiusCard") - 2) else nil,
		if glass then Factory.rim() elseif grid then Factory.stroke("Border", 0.5) else nil,
	}))
	self.Instance:SetAttribute("NoWindowDrag", self.collapsible or options.NavigateTo ~= nil or options.Toggle == true)

	self:_buildHeader()
	self:_buildBody()

	if options.Toggle then
		self:_buildSwitch()
	end

	self.registryKey = self.ctx.searchId
	if options.Searchable ~= false then
		self.cleanup:add(ctx.registry:add({
			id = self.registryKey,
			kind = "card",
			title = options.Title,
			subtitle = ctx.searchPath,
			keywords = `{options.Description or ""} {options.Keywords or ""}`,
			aliases = options.Aliases,
			icon = options.Icon or "three-sliders-horizontal",
			state = function()
				return if self.enabledId then (if ctx.store:get(self.enabledId) then "On" else "Off") else nil
			end,
			activate = function()
				self:Focus()
			end,
			visible = function()
				return self.visible
			end,
		}))
	end

	section:_refresh()
	return self
end

function Card.newDropdownGroup(section, options)
	options = table.clone(options or {})
	assert(options.DefaultEnabled == nil or type(options.DefaultEnabled) == "boolean", "DefaultEnabled must be a boolean")
	options.Layout = options.Layout or "CompactGrid"
	options.Toggle, options.Collapsible = true, true
	if options.DefaultEnabled ~= nil then options.Default = options.DefaultEnabled end
	local group = Card.new(section, options)
	group.ClassName = "ToggleDropdownGroup"
	return group
end

function Card:_buildHeader()
	local options = self.options
	local grid = self.grid

	local header = Factory.button({
		Name = "Header",
		Size = UDim2.fromScale(1, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
		LayoutOrder = 1,
		-- A plain toggle row is one big switch: pressing anywhere on it flips the feature.
		Active = self.collapsible or options.NavigateTo ~= nil or options.Toggle == true,
		Parent = self.Instance,
		Theme = { BackgroundColor3 = "SurfaceHover" },
	}, {
		Factory.padding(if options.Description then 9 else 12, PAD_X),
		-- A 44px row at least. With AutomaticSize, Roblox applies MinSize to the content and adds the padding
		-- on top, so the minimum leaves the padding out (a bare 44 made title-only rows 68px tall).
		Factory.new("UISizeConstraint", { MinSize = Vector2.new(0, 44 - (if options.Description then 9 else 12) * 2) }),
		Factory.list(10, not grid, {
			VerticalAlignment = Enum.VerticalAlignment.Center,
			HorizontalFlex = if grid then nil else Enum.UIFlexAlignment.None,
		}),
		-- Rounds the hover highlight so it follows the group's corners.
		if grid then nil else Factory.corner("LG"),
	})
	self.header = header
	header:SetAttribute("NoWindowDrag", self.collapsible or options.NavigateTo ~= nil or options.Toggle == true)

	if options.AnimatedIcon then
		local anim = AnimatedImage.new(Util.merge(options.AnimatedIcon, { Size = UDim2.fromOffset(ICON + 4, ICON + 4) }))
		anim.Instance.LayoutOrder = 1
		anim.Instance.Parent = header
		self.animation = anim
		self.cleanup:add(anim)
	elseif options.Icon then
		self.icon = Icons.create(options.Icon, ICON - 4, { LayoutOrder = 1, Parent = header })
	end

	local text = Factory.new("Frame", {
		Name = "Text",
		Size = UDim2.fromScale(if grid then 1 else 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
		LayoutOrder = 2,
		Parent = header,
	}, {
		Factory.list(2),
		if grid then nil else Factory.fill(),
	})

	local titleRow = Factory.new("Frame", {
		Size = UDim2.new(1, 0, 0, 20),
		BackgroundTransparency = 1,
		LayoutOrder = 1,
		Parent = text,
	}, { Factory.list(8, true) })

	self.titleLabel = Factory.text({
		Text = options.Title,
		Typography = "Feature",
		Size = UDim2.fromOffset(0, 20),
		AutomaticSize = Enum.AutomaticSize.X,
		LayoutOrder = 1,
		Parent = titleRow,
	}, { Factory.new("UIFlexItem", { FlexMode = Enum.UIFlexMode.Shrink }) })

	self.spinner = Icons.create({ Icon = "arrow-spin-clockwise", Color = "TextMuted" }, 14, {
		LayoutOrder = 3,
		Visible = false,
		Parent = titleRow,
	})

	self.descriptionLabel = Factory.text({
		Text = options.Description or "",
		Typography = "Description",
		TextWrapped = true,
		TextTruncate = if grid then Enum.TextTruncate.AtEnd else Enum.TextTruncate.None,
		Size = UDim2.new(1, 0, 0, if grid then 26 else 0),
		AutomaticSize = if grid then Enum.AutomaticSize.None else Enum.AutomaticSize.Y,
		TextYAlignment = Enum.TextYAlignment.Top,
		Visible = options.Description ~= nil,
		LayoutOrder = 2,
		Parent = text,
		Theme = { TextColor3 = "TextSecondary" },
	})

	self.actions = Factory.new("Frame", {
		Name = "Actions",
		Size = UDim2.fromScale(0, 0),
		AutomaticSize = Enum.AutomaticSize.XY,
		BackgroundTransparency = 1,
		LayoutOrder = 3,
		Parent = header,
	}, { Factory.list(6, true) })

	if grid then
		self.actions.AnchorPoint = Vector2.new(1, 0)
		self.actions.Position = UDim2.new(1, 0, 0, 0)
		local layout = header:FindFirstChildOfClass("UIListLayout")
		layout.Padding = UDim.new(0, 6)
		local top = Factory.new("Frame", {
			Size = UDim2.new(1, 0, 0, ICON + 4),
			BackgroundTransparency = 1,
			LayoutOrder = 1,
			Parent = header,
		})
		local icon = self.icon or (self.animation and self.animation.Instance)
		if icon then
			icon.Parent = top
			icon.AnchorPoint = Vector2.new(0, 0.5)
			icon.Position = UDim2.fromScale(0, 0.5)
		end
		self.actions.Parent = top
		self.actions.AnchorPoint = Vector2.new(1, 0.5)
		self.actions.Position = UDim2.fromScale(1, 0.5)
	end

	if options.Badge then
		self:SetBadge(options.Badge, options.BadgeKind)
	end

	if self.collapsible or options.NavigateTo then
		local chevron = Icons.create(if options.NavigateTo then { Icon = "chevron-small-right", Color = Color3.fromRGB(165, 165, 170) }
			else if grid then "chevron-small-right" else "chevron-small-down", if options.NavigateTo then 16 else 18, {
			Name = "Chevron",
			LayoutOrder = 10,
			Rotation = if options.NavigateTo or self.expanded or grid then 0 else -90,
			Parent = self.actions,
		})
		self.chevron = chevron
	end

	if self.collapsible or options.NavigateTo or options.Toggle then
		if grid then
			-- A tile lights up as a whole; its header only covers the top of it. Glass frosts denser under the pointer.
			local alpha = self.tileAlpha
			Interact.fill(header, {
				Idle = { "Surface", alpha },
				Hover = { "SurfaceHover", math.max(0.04, alpha - 0.12) },
				Press = { "SurfaceActive", math.max(0.04, alpha - 0.2) },
				Disabled = { "Surface", alpha },
			}, self.cleanup, self.Instance)
		else
			Interact.fill(header, Interact.Looks.Row, self.cleanup)
		end
		self.cleanup:connect(header.Activated, function()
			if self.disabled then
				return
			end
			if options.NavigateTo then
				self.section.page.window:SelectPage(options.NavigateTo)
			elseif self.collapsible then
				self:SetExpanded(not self:IsExpanded())
			elseif self.enabledId then
				self.ctx.store:set(self.enabledId, not self.ctx.store:get(self.enabledId))
			end
		end)
	end
end

function Card:_buildBody()
	local holder = Factory.new("Frame", {
		Name = "Body",
		Size = UDim2.new(1, 0, 0, 0),
		BackgroundTransparency = 1,
		ClipsDescendants = true,
		LayoutOrder = 2,
		Visible = false,
		Parent = self.Instance,
	})
	self.cleanup:add(holder)

	local inner = Factory.new("Frame", {
		Name = "Content",
		Size = UDim2.fromScale(1, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
		Parent = holder,
	}, {
		Factory.list(10),
		Factory.padding(2, PAD_X, 12, if self.icon or self.animation then PAD_X + ICON + 8 else PAD_X),
	})

	self.body, self.content = holder, inner
	if self.compactDropdowns then
		inner:FindFirstChildOfClass("UIListLayout"):Destroy()
		inner:FindFirstChildOfClass("UIPadding"):Destroy()
		inner.Name = "DropdownGridContainer"
		inner.AutomaticSize = Enum.AutomaticSize.None
		Factory.padding(12, PAD_X).Parent = inner
		self.dropdownLayout = Factory.new("UIGridLayout", {
			CellPadding = UDim2.fromOffset(10, 12),
			CellSize = UDim2.fromOffset(180, 54),
			SortOrder = Enum.SortOrder.LayoutOrder,
			Parent = inner,
		})
		self.cleanup:connect(inner:GetPropertyChangedSignal("AbsoluteSize"), function() self:_fitDropdownGrid() end)
		-- Fires when a field is shown or hidden; the height itself never depends on rendered measurements.
		self.cleanup:connect(self.dropdownLayout:GetPropertyChangedSignal("AbsoluteContentSize"), function()
			self:_fitDropdownHeight()
		end)
		self:_fitDropdownGrid()
	end
end

-- Height from columns and visible fields. Reading AbsoluteContentSize instead left a collapsed group (whose
-- layout reports nothing while hidden) at the height of an earlier, narrower layout, with empty rows.
function Card:_fitDropdownHeight()
	local shown = 0
	for _, control in self.controls do
		if control.visible ~= false then
			shown += 1
		end
	end
	local rows = math.ceil(shown / (self.dropdownColumns or 1))
	self.content.Size = UDim2.new(1, 0, 0, if rows > 0 then rows * 54 + (rows - 1) * 12 + 24 else 0)
end

function Card:_fitDropdownGrid()
	local width = math.floor(self.content.AbsoluteSize.X / self.ctx.scale() + 0.001) - PAD_X * 2
	if width <= 0 then return end
	local columns = if width >= 590 then 3 elseif width >= 370 then 2 else 1
	-- Two pixels of hysteresis keep a boundary from oscillating during resize/scale rounding.
	if self.dropdownColumns == 3 and width >= 588 then columns = 3
	elseif self.dropdownColumns == 2 and width >= 368 and width < 590 then columns = 2 end
	if type(self.options.Columns) == "number" then columns = math.min(columns, self.options.Columns) end
	if self.options.Responsive == false and type(self.options.Columns) == "number" then
		columns = math.min(self.options.Columns, math.max(1, math.floor((width + 10) / 180)))
	end
	self.dropdownColumns = columns
	local cell = math.max(1, math.floor((width - 10 * (columns - 1)) / columns))
	if self.dropdownCell ~= cell then
		self.dropdownCell = cell
		self.dropdownLayout.CellSize = UDim2.fromOffset(cell, 54)
	end
	self.dropdownLayout.FillDirectionMaxCells = columns
	self:_fitDropdownHeight()
end

function Card:_buildSwitch()
	local options, store = self.options, self.ctx.store
	local track, render = Toggle.switch()
	track.LayoutOrder = 5
	track.Parent = self.actions
	self.switch = track

	local id, value = store:define(if options.Id then `{options.Id}.enabled` else nil, options.Default == true)
	self.enabledId = id
	render(value)
	self.cleanup:add(store:observe(id, function(on)
		render(on)
		Util.safeCall(options.Callback, on)
	end))
	self.cleanup:add(function()
		store:remove(id)
	end)
	self.cleanup:connect(track.Activated, function()
		if not self.disabled then
			store:set(id, not store:get(id))
		end
	end)
end

function Card:_naturalHeight(): number
	return self.content.AbsoluteSize.Y / self.ctx.scale()
end

function Card:_hasBody(): boolean
	return self.count > 0
end

-- Open bodies auto-size to their content; only the transition uses a measured, fixed height.
function Card:_layoutBody(animate: boolean)
	local holder = self.body
	if self.grid then
		return
	end
	local open = self.expanded and self:_hasBody()
	local token = {}
	self.animToken = token

	local function settle()
		if self.animToken ~= token then
			return
		end
		holder.AutomaticSize = if open then Enum.AutomaticSize.Y else Enum.AutomaticSize.None
		holder.Size = UDim2.new(1, 0, 0, 0)
		holder.Visible = open
	end

	if not animate or Animations.reducedMotion then
		settle()
		return
	end

	local from = holder.AbsoluteSize.Y / self.ctx.scale()
	holder.Visible = true
	holder.AutomaticSize = Enum.AutomaticSize.None
	holder.Size = UDim2.new(1, 0, 0, from)
	local target = if open then self:_naturalHeight() else 0
	local tween = Animations.tween(holder, { Size = UDim2.new(1, 0, 0, target) }, Theme.Motion.Expand, Enum.EasingStyle.Quint)
	if tween then
		tween.Completed:Once(settle)
	else
		settle()
	end
end

function Card:SetExpanded(expanded: boolean, instant: boolean?)
	if not self.collapsible then
		return
	end
	if self.grid then
		if expanded then
			self:_openInspector()
		elseif self.inspector then
			self.inspector.close()
		end
		return
	end
	self.expanded = expanded
	if self.chevron then
		Animations.tween(self.chevron, { Rotation = if expanded then 0 else -90 }, if instant then 0 else Theme.Motion.Expand)
	end
	self:_layoutBody(not instant)
end

function Card:IsExpanded(): boolean
	return if self.grid then self.inspector ~= nil else self.expanded
end

function Card:_openInspector()
	if self.inspector then
		return
	end
	local surface = PopupManager.surface(340, { Name = "CardInspector" })
	Factory.list(0).Parent = surface

	local head = Factory.new("Frame", {
		Size = UDim2.fromScale(1, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
		LayoutOrder = 1,
		Parent = surface,
	}, { Factory.padding(14, PAD_X, 10, PAD_X), Factory.list(3) })
	Factory.text({
		Text = self.options.Title,
		Typography = "Feature",
		Size = UDim2.new(1, 0, 0, 20),
		Parent = head,
	})
	if self.options.Description then
		Factory.text({
			Text = self.options.Description,
			Typography = "Description",
			TextWrapped = true,
			TextTruncate = Enum.TextTruncate.None,
			Size = UDim2.fromScale(1, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			LayoutOrder = 2,
			Parent = head,
			Theme = { TextColor3 = "TextSecondary" },
		})
	end

	local content = self.content
	content.Parent = surface
	content.LayoutOrder = 2
	local padding = content:FindFirstChildOfClass("UIPadding")
	local oldLeft = padding.PaddingLeft
	padding.PaddingLeft = UDim.new(0, PAD_X)

	if self.count == 0 then
		Factory.text({
			Name = "Empty",
			Text = "No settings for this feature yet.",
			Size = UDim2.new(1, 0, 0, 20),
			LayoutOrder = -1,
			Parent = content,
			Theme = { TextColor3 = "TextMuted" },
		})
	end

	self.inspector = self.ctx.popups:open({
		content = surface,
		anchor = self.Instance,
		gap = 8,
		group = "feature",
		policy = self.options.Popover,
		onClose = function()
			for _, control in self.controls do
				if control.stopDrag then control.stopDrag() end
			end
			local empty = content:FindFirstChild("Empty")
			if empty then
				empty:Destroy()
			end
			padding.PaddingLeft = oldLeft
			content.Parent = self.body
			self.inspector = nil
		end,
	})
end

function Card:_add(kind: string, options: { [string]: any })
	local class = CONTROLS[kind]
	options = table.clone(options or {})
	local usedChoices
	if options.Id then
		for _, existing in self.controls do
			assert(existing.options.Id ~= options.Id, `Element id "{options.Id}" already exists in this card`)
		end
	end
	if self.compactDropdowns then
		assert(kind == "Dropdown", "CompactGrid groups accept dropdowns only")
		options._CompactGrid = true
	end
	if self.options.UniqueChoices and kind == "Dropdown" then
		assert(options.Multi ~= true, "UniqueChoices requires single-select dropdowns")
		local used = {}
		usedChoices = used
		for _, field in self.controls do used[field:GetValue()] = true end
		if options.Default == nil or used[options.Default] then
			options.Default = nil
			for _, item in options.Options or {} do
				local value = if type(item) == "table" then item.Value else item
				if value ~= nil and not used[value] then options.Default = value break end
			end
			assert(options.Default ~= nil, "UniqueChoices requires an unused option for each slot")
		end
	end
	self.controlOrder = (self.controlOrder or 0) + 1
	options._SearchId = `{self.ctx.searchId}/control:{options.Id or self.controlOrder}`
	options.LayoutOrder = options.LayoutOrder or self.count + 1
	local control
	if kind == "ToggleDropdownGroup" then
		local host = setmetatable({
			ctx = self.ctx, container = self.content, grid = false, order = 0, cards = {},
			_refresh = function() end, _forget = function() end,
		}, { __index = self.section })
		control = Card.newDropdownGroup(host, options)
		control.Instance.LayoutOrder = options.LayoutOrder
	else
		control = class.new(self.ctx, self.content, options)
	end
	self.count += 1
	if self.options.UniqueChoices and kind == "Dropdown" then
		if usedChoices[control:GetValue()] then control:SetValue(options.Default) end
		local setValue = control.SetValue
		control.SetValue = function(field, value)
			local previous = field:GetValue()
			if previous == value then return end
			local valid = false
			for _, item in field.items do
				if (if type(item) == "table" then item.Value else item) == value then valid = true break end
			end
			assert(valid, "UniqueChoices value must be in Options")
			for _, other in self.controls do
				if other ~= field and other:GetValue() == value then
					local canSwap = false
					for _, item in other.items do
						if (if type(item) == "table" then item.Value else item) == previous then canSwap = true break end
					end
					assert(canSwap, "UniqueChoices slots must support the swapped value")
					setValue(other, previous)
					break
				end
			end
			setValue(field, value)
		end
	end
	control.kind = kind
	control.onDestroy = function(c)
		local index = table.find(self.controls, c)
		if index then
			table.remove(self.controls, index)
			self.count -= 1
			if self.compactDropdowns then self:_fitDropdownHeight() end
			self:_layoutBody(false)
		end
	end
	table.insert(self.controls, control)
	if self.disabled then
		control:SetDisabled(true)
	end
	if self.compactDropdowns then self:_fitDropdownHeight() end
	self:_layoutBody(false)
	return control
end

function Card:AddToggleDropdownGroup(options)
	return self:_add("ToggleDropdownGroup", options)
end

for kind in CONTROLS do
	Card["Add" .. kind] = function(self, options)
		return self:_add(kind, options)
	end
end

-- Several actions on one wrapping line. Loaded on first use.
function Card:AddButtonRow(options)
	CONTROLS.ButtonRow = CONTROLS.ButtonRow or require(Components.ButtonRow)
	return self:_add("ButtonRow", options)
end

function Card:AddAnimatedImage(options)
	return self:_add("Image", options)
end

function Card:AddAction(options: { Icon: string?, Text: string?, Tooltip: string?, Callback: (() -> ())? })
	local button
	if options.Text then
		button = require(Components.Button).make({ Text = options.Text, Icon = options.Icon, Variant = options.Variant, Callback = options.Callback })
	else
		button = Display.iconButton(options.Icon or "three-dots-horizontal", 26, options.Callback)
	end
	button.LayoutOrder = 4
	button.Parent = self.actions
	if options.Tooltip then
		self.cleanup:add(Display.tooltip(self.ctx.popups, button, options.Tooltip))
	end
	self.cleanup:add(button)
	return button
end

function Card:SetBadge(text: string?, kind: string?)
	if self.badge then
		self.badge:Destroy()
		self.badge = nil
	end
	if text then
		self.badge = Display.badge(text, kind)
		self.badge.LayoutOrder = 2
		self.badge.Parent = self.titleLabel.Parent
	end
end

function Card:SetLoading(loading: boolean)
	self.spinner.Visible = loading
	if self.stopSpin then
		self.stopSpin()
		self.stopSpin = nil
	end
	if loading and self.section.page.window.visible then
		self.stopSpin = Animations.spin(self.spinner)
	end
end

function Card:SetTitle(title: string)
	self.options.Title = title
	self.titleLabel.Text = title
	self.ctx.searchPath = `{self.section.ctx.searchPath} › {title}`
	self.ctx.cardTitle = title
	self.ctx.registry:update(self.registryKey, { title = title })
	for _, control in self.controls do
		if control.ClassName == "ToggleDropdownGroup" then control:SetTitle(control.options.Title) end
		if control.registryKey then
			self.ctx.registry:update(control.registryKey, {
				subtitle = self.ctx.searchPath,
				title = if control.searchTitle then control:searchTitle() else control.options.Title,
			})
		end
	end
end

function Card:SetDescription(description: string?)
	self.options.Description = description
	self.descriptionLabel.Text = description or ""
	self.descriptionLabel.Visible = description ~= nil
	self.ctx.registry:update(self.registryKey, { keywords = `{description or ""} {self.options.Keywords or ""}` })
end

function Card:GetEnabled(): boolean?
	return if self.enabledId then self.ctx.store:get(self.enabledId) else nil
end

function Card:SetEnabled(on: boolean)
	if self.enabledId then
		self.ctx.store:set(self.enabledId, on == true)
	end
end

function Card:SetDisabled(disabled: boolean)
	self.disabled = disabled
	self.header.Interactable = not disabled
	if self.switch then
		self.switch.Interactable = not disabled
	end
	Theme.setTextDisabled(self.titleLabel, disabled)
	Theme.setTextDisabled(self.descriptionLabel, disabled)
	if self.icon and self.icon:IsA("TextLabel") then
		Theme.setTextDisabled(self.icon, disabled)
	end
	for _, control in self.controls do
		control:SetDisabled(disabled)
	end
end

function Card:SetVisible(visible: boolean)
	self.visible = visible
	self.Instance.Visible = visible
	self.section:_refresh()
end

function Card:Focus()
	self.ctx.locate(self.Instance, function()
		if self.collapsible and not self:IsExpanded() then
			self:SetExpanded(true)
		end
	end)
	self:Flash()
end

function Card:Flash()
	local target = if self.grid then self.Instance else self.header
	local rest = if self.grid then self.tileAlpha else 1
	Theme.bind(target, { BackgroundColor3 = "SurfaceActive" })
	target.BackgroundTransparency = 0
	task.delay(0.35, function()
		Animations.tween(target, { BackgroundTransparency = rest }, 0.6)
		task.delay(0.6, function()
			Theme.bind(target, { BackgroundColor3 = if self.grid then "Surface" else "SurfaceHover" })
		end)
	end)
end

function Card:GetControls()
	return table.clone(self.controls)
end

function Card:Destroy()
	if self.destroyed then
		return
	end
	self.destroyed = true
	if self.inspector then
		self.inspector.close()
	end
	for i = #self.controls, 1, -1 do
		self.controls[i].onDestroy = nil
		self.controls[i]:Destroy()
	end
	if self.stopSpin then
		self.stopSpin()
	end
	self.cleanup:clean()
	self.section:_forget(self)
	if self.onDestroy then self.onDestroy(self) end
end

return Card

end

-- Components/ColorPicker
loaders[nodes["Components/ColorPicker"]] = function(script, require)
local Core = script.Parent.Parent.Core
local Overlays = script.Parent.Parent.Overlays
local Theme = require(Core.Theme)
local Factory = require(Core.Factory)
local Input = require(Core.Input)
local Util = require(Core.Util)
local PopupManager = require(Overlays.PopupManager)
local Control = require(script.Parent.Control)

local WIDTH = 240
local MAX_RECENT = 8

local recent: { Color3 } = {}

local ColorPicker = Control.extend("ColorPicker")

local function remember(color: Color3)
	for i = #recent, 1, -1 do
		if recent[i]:ToHex() == color:ToHex() then
			table.remove(recent, i)
		end
	end
	table.insert(recent, 1, color)
	recent[MAX_RECENT + 1] = nil
end

local function bar(height: number, order: number, parent: Instance)
	return Factory.button({
		Size = UDim2.new(1, 0, 0, height),
		BackgroundTransparency = 0,
		BackgroundColor3 = Color3.new(1, 1, 1),
		LayoutOrder = order,
		Parent = parent,
	}, { Factory.corner(height // 2) })
end

local function cursor(parent: Instance, size: number)
	return Factory.new("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Size = UDim2.fromOffset(size, size),
		BackgroundTransparency = 1,
		ZIndex = 3,
		Parent = parent,
	}, {
		Factory.corner(size // 2),
		Factory.new("UIStroke", { Color = Color3.new(1, 1, 1), Thickness = 2 }),
	})
end

local function field(width: number, order: number, parent: Instance)
	local box = Factory.new("Frame", {
		Size = UDim2.fromOffset(width, 26),
		LayoutOrder = order,
		Parent = parent,
		Theme = { BackgroundColor3 = "SurfaceActive" },
	}, { Factory.corner("SM"), Factory.padding(0, 8) })
	return Factory.text({
		ClassName = "TextBox",
		Size = UDim2.fromScale(1, 1),
		ClearTextOnFocus = false,
		Typography = "Description",
		TextXAlignment = Enum.TextXAlignment.Center,
		TextTruncate = Enum.TextTruncate.None,
		Parent = box,
	})
end

function ColorPicker.new(ctx, parent, options)
	local self = setmetatable(Control.new(ctx, parent, options), ColorPicker)
	self.hasAlpha = options.Transparency ~= nil

	local swatch = Factory.button({
		Name = "Swatch",
		Size = UDim2.fromOffset(44, 24),
		BackgroundTransparency = 0,
		LayoutOrder = 2,
		Parent = self.widget,
	}, { Factory.corner("SM"), Factory.stroke("Border") })
	self.swatch = swatch

	self.hexLabel = Factory.text({
		Size = UDim2.fromOffset(62, 24),
		Typography = "Description",
		TextXAlignment = Enum.TextXAlignment.Right,
		LayoutOrder = 1,
		Parent = self.widget,
		Theme = { TextColor3 = "TextSecondary" },
	})

	local store = ctx.store
	if self.hasAlpha then
		self.alphaId = store:define(if options.Id then `{options.Id}.transparency` else nil, math.clamp(options.Transparency, 0, 1))
		self.cleanup:add(store:observe(self.alphaId, function(alpha)
			swatch.BackgroundTransparency = alpha
			Util.safeCall(options.Callback, self:GetValue(), alpha)
			if self.renderInspector then
				self.renderInspector()
			end
		end))
		swatch.BackgroundTransparency = store:get(self.alphaId)
		self.cleanup:add(function()
			store:remove(self.alphaId)
		end)
	end

	local callback = options.Callback
	self.options = Util.merge(options, {
		Callback = function(color)
			if callback then
				callback(color, self:GetTransparency())
			end
		end,
	})
	self:bind(options.Default or Color3.new(1, 1, 1), function(color)
		swatch.BackgroundColor3 = color
		self.hexLabel.Text = "#" .. string.upper(color:ToHex())
		if self.renderInspector then
			self.renderInspector()
		end
	end)

	self.cleanup:connect(swatch.Activated, function()
		if self.popup then
			self:Close()
		elseif not self.disabled then
			self:Open()
		end
	end)
	self.cleanup:add(function()
		self:Close()
	end)

	self:register("color picker hex rgb")
	return self
end

function ColorPicker:GetTransparency(): number
	return if self.alphaId then self.ctx.store:get(self.alphaId) else 0
end

function ColorPicker:SetTransparency(alpha: number)
	if self.alphaId then
		self.ctx.store:set(self.alphaId, math.clamp(alpha, 0, 1))
	end
end

function ColorPicker:normalize(value)
	if typeof(value) == "Color3" then
		return value
	end
	if type(value) == "string" then
		local ok, color = pcall(Color3.fromHex, value)
		if ok then
			return color
		end
	end
	return self:GetValue()
end

function ColorPicker:stateText()
	return "#" .. string.upper(self:GetValue():ToHex())
end

function ColorPicker:Open()
	if self.popup then
		return
	end
	local h, s, v = self:GetValue():ToHSV()

	local surface = PopupManager.surface(WIDTH, { Name = "ColorInspector" })
	Factory.list(10).Parent = surface
	Factory.padding(12).Parent = surface

	local sv = Factory.button({
		Size = UDim2.new(1, 0, 0, 140),
		BackgroundTransparency = 0,
		LayoutOrder = 1,
		ClipsDescendants = false,
		Parent = surface,
	}, { Factory.corner("MD") })
	local white = Factory.new("Frame", {
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Color3.new(1, 1, 1),
		Parent = sv,
	}, {
		Factory.corner("MD"),
		Factory.new("UIGradient", { Transparency = NumberSequence.new(0, 1) }),
	})
	Factory.new("Frame", {
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Color3.new(0, 0, 0),
		ZIndex = 2,
		Parent = sv,
	}, {
		Factory.corner("MD"),
		Factory.new("UIGradient", { Rotation = 90, Transparency = NumberSequence.new(1, 0) }),
	})
	white.ZIndex = 1
	local svCursor = cursor(sv, 12)

	local hueBar = bar(14, 2, surface)
	local stops = {}
	for i = 0, 6 do
		table.insert(stops, ColorSequenceKeypoint.new(i / 6, Color3.fromHSV(i / 6 % 1, 1, 1)))
	end
	Factory.new("UIGradient", { Color = ColorSequence.new(stops), Parent = hueBar })
	local hueCursor = cursor(hueBar, 16)

	local alphaBar, alphaCursor, alphaGradient
	if self.hasAlpha then
		alphaBar = bar(14, 3, surface)
		alphaGradient = Factory.new("UIGradient", { Transparency = NumberSequence.new(0, 1), Parent = alphaBar })
		alphaCursor = cursor(alphaBar, 16)
	end

	local inputs = Factory.new("Frame", {
		Size = UDim2.new(1, 0, 0, 26),
		BackgroundTransparency = 1,
		LayoutOrder = 4,
		Parent = surface,
	}, { Factory.list(6, true) })
	local hexBox = field(78, 1, inputs)
	local rgbBoxes = { field(40, 2, inputs), field(40, 3, inputs), field(40, 4, inputs) }
	local alphaBox = if self.hasAlpha then field(40, 5, inputs) else nil

	local recentRow = Factory.new("Frame", {
		Size = UDim2.new(1, 0, 0, 20),
		BackgroundTransparency = 1,
		LayoutOrder = 5,
		Visible = #recent > 0,
		Parent = surface,
	}, { Factory.list(6, true) })

	local function commit()
		self:SetValue(Color3.fromHSV(h, s, v))
	end

	local function render()
		local color = Color3.fromHSV(h, s, v)
		sv.BackgroundColor3 = Color3.fromHSV(h, 1, 1)
		svCursor.Position = UDim2.fromScale(s, 1 - v)
		hueCursor.Position = UDim2.fromScale(h, 0.5)
		if alphaBar then
			alphaBar.BackgroundColor3 = color
			alphaCursor.Position = UDim2.fromScale(self:GetTransparency(), 0.5)
			alphaGradient.Transparency = NumberSequence.new(0, 0.9)
			if not alphaBox:IsFocused() then
				alphaBox.Text = `{math.round((1 - self:GetTransparency()) * 100)}%`
			end
		end
		if not hexBox:IsFocused() then
			hexBox.Text = "#" .. string.upper(color:ToHex())
		end
		local rgb = { color.R, color.G, color.B }
		for i, box in rgbBoxes do
			if not box:IsFocused() then
				box.Text = tostring(math.round(rgb[i] * 255))
			end
		end
	end

	self.renderInspector = function()
		local color = self:GetValue()
		if Color3.fromHSV(h, s, v):ToHex() ~= color:ToHex() then
			h, s, v = color:ToHSV()
		end
		render()
	end

	local function dragArea(area: GuiButton, onPoint: (Vector2) -> ())
		area.InputBegan:Connect(function(input)
			if Input.isPointer(input) then
				self.stopDrag = Input.drag(input, function(point)
					local rel = (point - area.AbsolutePosition) / area.AbsoluteSize
					onPoint(Vector2.new(math.clamp(rel.X, 0, 1), math.clamp(rel.Y, 0, 1)))
				end)
			end
		end)
	end
	dragArea(sv, function(rel)
		s, v = rel.X, 1 - rel.Y
		commit()
		render()
	end)
	dragArea(hueBar, function(rel)
		h = rel.X
		commit()
		render()
	end)
	if alphaBar then
		dragArea(alphaBar, function(rel)
			self:SetTransparency(rel.X)
		end)
	end

	hexBox.FocusLost:Connect(function()
		local text = string.gsub(hexBox.Text, "#", "")
		local ok, color = pcall(Color3.fromHex, text)
		if ok and #text == 6 then
			h, s, v = color:ToHSV()
			commit()
		end
		hexBox.Text = ""
		render()
	end)
	for i, box in rgbBoxes do
		box.FocusLost:Connect(function()
			local color = Color3.fromHSV(h, s, v)
			local rgb = { color.R * 255, color.G * 255, color.B * 255 }
			local n = tonumber(box.Text)
			if n then
				rgb[i] = math.clamp(math.round(n), 0, 255)
				h, s, v = Color3.fromRGB(rgb[1], rgb[2], rgb[3]):ToHSV()
				commit()
			end
			box.Text = ""
			render()
		end)
	end
	if alphaBox then
		alphaBox.FocusLost:Connect(function()
			local n = tonumber((string.gsub(alphaBox.Text, "%%", "")))
			if n then
				self:SetTransparency(1 - math.clamp(n, 0, 100) / 100)
			end
			alphaBox.Text = ""
			render()
		end)
	end

	for i, color in recent do
		local chip = Factory.button({
			Size = UDim2.fromOffset(20, 20),
			BackgroundTransparency = 0,
			BackgroundColor3 = color,
			LayoutOrder = i,
			Parent = recentRow,
		}, { Factory.corner("SM"), Factory.stroke("Border") })
		chip.Activated:Connect(function()
			h, s, v = color:ToHSV()
			commit()
			render()
		end)
	end

	render()
	self.popup = self.ctx.popups:open({
		content = surface,
		anchor = self.swatch,
		align = "right",
		onClose = function()
			if self.stopDrag then
				self.stopDrag()
			end
			remember(self:GetValue())
			self.popup = nil
			self.renderInspector = nil
		end,
	})
end

function ColorPicker:Close()
	if self.popup then
		self.popup.close()
	end
end

return ColorPicker

end

-- Components/Control
loaders[nodes["Components/Control"]] = function(script, require)
local Core = script.Parent.Parent.Core
local Theme = require(Core.Theme)
local Factory = require(Core.Factory)
local Animations = require(Core.Animations)
local Interact = require(Core.Interact)
local Cleanup = require(Core.Cleanup)
local Util = require(Core.Util)

-- How much of a fill survives while its control is disabled.
local DISABLED_OPACITY = 0.45
-- Fill transparency a control had before it was disabled, restored when it is enabled again.
local enabledAlpha = setmetatable({}, { __mode = "k" })

-- Shared base for every control: a row with title/description on the left and a widget on the right.
local Control = {}
Control.__index = Control

export type Context = {
	store: any,
	registry: any,
	popups: any,
	notify: (any) -> (),
	locate: (() -> ())?,
	pageTitle: string?,
	cardTitle: string?,
}

-- clickable: the row itself is a button, so a small widget (a switch) can be operated from anywhere on its row.
function Control.new(ctx: Context, parent: GuiObject, options: { [string]: any }, stacked: boolean?, clickable: boolean?)
	local self = setmetatable({
		ctx = ctx,
		options = options,
		cleanup = Cleanup.new(),
		disabled = false,
		visible = true,
	}, Control)

	local hasText = options.Title ~= nil or options.Description ~= nil
	local row = {
		Name = options.Id or options.Title or "Control",
		Size = UDim2.fromScale(1, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
		LayoutOrder = options.LayoutOrder or 0,
	}
	if clickable then
		row.AutoButtonColor, row.Text = false, ""
	end
	self.Instance = self.cleanup:add(Factory.new(if clickable then "TextButton" else "Frame", row, {
		Factory.list(if stacked then 8 else 12, not stacked, {
			VerticalAlignment = Enum.VerticalAlignment.Center,
			HorizontalFlex = if stacked then nil else Enum.UIFlexAlignment.None,
		}),
	}))

	if hasText then
		local text = Factory.new("Frame", {
			Name = "Text",
			Size = UDim2.fromScale(if stacked then 1 else 0, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			BackgroundTransparency = 1,
			LayoutOrder = 1,
			Parent = self.Instance,
		}, {
			Factory.list(2),
			if stacked then nil else Factory.fill(),
		})

		self.titleLabel = Factory.text({
			Text = options.Title or "",
			Size = UDim2.new(1, 0, 0, 18),
			Visible = options.Title ~= nil,
			LayoutOrder = 1,
			Parent = text,
		})

		self.descriptionLabel = Factory.text({
			Text = options.Description or "",
			Typography = "Description",
			TextWrapped = true,
			TextTruncate = Enum.TextTruncate.None,
			Size = UDim2.fromScale(1, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			Visible = options.Description ~= nil,
			LayoutOrder = 2,
			Parent = text,
			Theme = { TextColor3 = "TextSecondary" },
		})
	end

	self.widget = Factory.new("Frame", {
		Name = "Widget",
		Size = if stacked then UDim2.fromScale(1, 0) else UDim2.fromScale(0, 0),
		AutomaticSize = if stacked then Enum.AutomaticSize.Y else Enum.AutomaticSize.XY,
		BackgroundTransparency = 1,
		LayoutOrder = 2,
		Parent = self.Instance,
	}, {
		Factory.list(8, not stacked, { HorizontalAlignment = Enum.HorizontalAlignment.Right }),
	})

	self.Instance.Parent = parent
	return self
end

-- Binds this control to a store flag. apply(value) renders, called now and on every change.
function Control:bind(default: any, apply: (any) -> ())
	self.Instance:SetAttribute("NoWindowDrag", true)
	local options, store = self.options, self.ctx.store
	local id, value = store:define(options.Id, default)
	self.id = id
	self.cleanup:add(store:observe(id, function(new)
		apply(new)
		Util.safeCall(options.Callback, new)
	end))
	self.cleanup:add(function()
		store:remove(id)
	end)
	apply(value)
	return id
end

function Control:register(kind: string?)
	local options = self.options
	if not options.Title or options.Searchable == false then
		return
	end
	local ctx = self.ctx
	local key = options._SearchId or `{ctx.searchId}/control:{options.Id or options.LayoutOrder or options.Title}`
	self.registryKey = key
	self.cleanup:add(ctx.registry:add({
		id = key,
		kind = "control",
		title = options.Title,
		subtitle = ctx.searchPath,
		keywords = `{kind or ""} {options.Keywords or ""} {options.Description or ""}`,
		aliases = options.Aliases,
		icon = options.Icon or "three-sliders-horizontal",
		state = function()
			return self:stateText()
		end,
		activate = function()
			if ctx.locate then
				ctx.locate(self.Instance)
			end
		end,
		visible = function()
			return self.visible
		end,
	}))
end

function Control:stateText(): string?
	return nil
end

function Control:GetValue(): any
	return if self.id then self.ctx.store:get(self.id) else nil
end

function Control:SetValue(value: any)
	if self.id then
		self.ctx.store:set(self.id, self:normalize(value))
	end
end

function Control:normalize(value: any): any
	return value
end

-- Simple controls set this so their fills fade with their text. Composite workspaces manage their own states.
Control.dimsWhenDisabled = false

local function dimFill(inst: GuiObject, disabled: boolean)
	if disabled then
		local alpha = inst.BackgroundTransparency
		if enabledAlpha[inst] == nil and type(alpha) == "number" and alpha < 1 then
			enabledAlpha[inst] = alpha
			Animations.tween(inst, { BackgroundTransparency = 1 - (1 - alpha) * DISABLED_OPACITY })
		end
	elseif enabledAlpha[inst] ~= nil then
		Animations.tween(inst, { BackgroundTransparency = enabledAlpha[inst] })
		enabledAlpha[inst] = nil
	end
end

function Control:SetDisabled(disabled: boolean)
	self.disabled = disabled
	self.Instance.Interactable = not disabled
	local alpha = if disabled then 0.55 else 0
	local dims = self.dimsWhenDisabled
	for _, inst in self.Instance:GetDescendants() do
		if inst:IsA("TextLabel") or inst:IsA("TextButton") or inst:IsA("TextBox") then
			Theme.setTextDisabled(inst, disabled)
		elseif inst:IsA("ImageLabel") then
			inst.ImageTransparency = alpha
		end
		if dims and inst:IsA("GuiObject") then
			if Interact.painted[inst] then
				-- Painted surfaces show their own Disabled look as soon as they stop being interactable.
				if inst:IsA("GuiButton") then
					inst.Interactable = not disabled
				end
			else
				dimFill(inst, disabled)
			end
		end
	end
end

function Control:SetVisible(visible: boolean)
	self.visible = visible
	self.Instance.Visible = visible
end

function Control:SetTitle(title: string)
	self.options.Title = title
	if self.registryKey then
		self.ctx.registry:update(self.registryKey, { title = title })
	end
	if self.titleLabel then
		self.titleLabel.Text = title
		self.titleLabel.Visible = true
	end
end

function Control:SetDescription(description: string?)
	self.options.Description = description
	if self.descriptionLabel then
		self.descriptionLabel.Text = description or ""
		self.descriptionLabel.Visible = description ~= nil
	end
end

function Control:Destroy()
	if self.destroyed then
		return
	end
	self.destroyed = true
	self.cleanup:clean()
	if self.onDestroy then
		self.onDestroy(self)
	end
end

function Control.extend(name: string)
	local class = setmetatable({}, { __index = Control })
	class.__index = class
	class.ClassName = name
	return class
end

return Control

end

-- Components/Display
loaders[nodes["Components/Display"]] = function(script, require)
local Core = script.Parent.Parent.Core
local Theme = require(Core.Theme)
local Factory = require(Core.Factory)
local Animations = require(Core.Animations)
local Icons = require(Core.Icons)
local Interact = require(Core.Interact)
local Util = require(Core.Util)
local Control = require(script.Parent.Control)
local AnimatedImage = require(script.Parent.AnimatedImage)

local Display = {}

local BADGE_TOKENS = {
	Neutral = { "SurfaceActive", "TextSecondary" },
	Success = { "Success", "Success" },
	Warning = { "Warning", "Warning" },
	Danger = { "Danger", "Danger" },
	Accent = { "Accent", "Accent" },
}

function Display.badge(text: string, kind: string?): Frame
	local tokens = BADGE_TOKENS[kind or "Neutral"] or BADGE_TOKENS.Neutral
	local tinted = kind ~= nil and kind ~= "Neutral"
	local badge = Factory.new("Frame", {
		Name = "Badge",
		Size = UDim2.fromOffset(0, 20),
		AutomaticSize = Enum.AutomaticSize.X,
		BackgroundTransparency = if tinted then 0.84 else 0,
		Theme = { BackgroundColor3 = tokens[1] },
	}, {
		Factory.corner("SM"),
		Factory.padding(0, 7),
	})
	Factory.text({
		Name = "Label",
		Text = text,
		Typography = "Badge",
		Size = UDim2.fromScale(0, 1),
		AutomaticSize = Enum.AutomaticSize.X,
		TextTruncate = Enum.TextTruncate.None,
		Parent = badge,
		Theme = { TextColor3 = tokens[2] },
	})
	return badge
end

-- Centred placeholder for a list, page or search with nothing to show: an icon, a line, and what to do next.
function Display.empty(options: { Icon: string?, Title: string, Hint: string?, Height: number? }): Frame
	local frame = Factory.new("Frame", {
		Name = "Empty",
		Size = UDim2.new(1, 0, 0, options.Height or 120),
		BackgroundTransparency = 1,
	}, {
		Factory.list(6, false, {
			HorizontalAlignment = Enum.HorizontalAlignment.Center,
			VerticalAlignment = Enum.VerticalAlignment.Center,
		}),
		Factory.padding(8, 16),
	})
	if options.Icon then
		Icons.create({ Icon = options.Icon, Color = "TextMuted" }, 22, { LayoutOrder = 1, Parent = frame })
	end
	Factory.text({
		Name = "Title",
		Text = options.Title,
		TextXAlignment = Enum.TextXAlignment.Center,
		Size = UDim2.new(1, 0, 0, 18),
		LayoutOrder = 2,
		Parent = frame,
		Theme = { TextColor3 = "TextSecondary" },
	})
	if options.Hint then
		Factory.text({
			Name = "Hint",
			Text = options.Hint,
			Typography = "Description",
			TextXAlignment = Enum.TextXAlignment.Center,
			TextWrapped = true,
			TextTruncate = Enum.TextTruncate.None,
			Size = UDim2.fromScale(1, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			LayoutOrder = 3,
			Parent = frame,
			Theme = { TextColor3 = "TextMuted" },
		})
	end
	return frame
end

-- Label: title + optional value on the right.
local Label = Control.extend("Label")
Label.dimsWhenDisabled = true
Display.Label = Label

function Label.new(ctx, parent, options)
	local self = setmetatable(Control.new(ctx, parent, options), Label)
	self.valueLabel = Factory.text({
		Text = options.Value or "",
		Size = UDim2.fromOffset(0, 18),
		AutomaticSize = Enum.AutomaticSize.X,
		TextTruncate = Enum.TextTruncate.None,
		Visible = options.Value ~= nil,
		Parent = self.widget,
		Theme = { TextColor3 = "TextSecondary" },
	})
	return self
end

function Label:SetValue(value: any)
	self.valueLabel.Text = tostring(value)
	self.valueLabel.Visible = value ~= nil
end

function Label:GetValue()
	return self.valueLabel.Text
end

-- Paragraph: wrapped body copy.
local Paragraph = Control.extend("Paragraph")
Display.Paragraph = Paragraph

function Paragraph.new(ctx, parent, options)
	local self = setmetatable(Control.new(ctx, parent, {
		Title = options.Title,
		LayoutOrder = options.LayoutOrder,
		Description = options.Content or options.Text or "",
	}, true), Paragraph)
	self.options = options
	self.widget.Visible = false
	return self
end

function Paragraph:SetValue(text: string)
	self:SetDescription(text)
end

function Paragraph:GetValue()
	return self.options.Description or self.options.Content or self.options.Text
end

-- Divider
local Divider = Control.extend("Divider")
Display.Divider = Divider

function Divider.new(_ctx, parent, options)
	local self = setmetatable({ options = options, visible = true, cleanup = require(Core.Cleanup).new() }, Divider)
	self.Instance = self.cleanup:add(Factory.new("Frame", {
		Name = "Divider",
		Size = UDim2.new(1, 0, 0, 1),
		LayoutOrder = options.LayoutOrder or 0,
		Parent = parent,
		Theme = { BackgroundColor3 = "Border" },
	}))
	self.Instance.BackgroundTransparency = 0.4
	return self
end

function Divider:GetValue()
	return nil
end

-- Status badge row
local Status = Control.extend("Status")
Status.dimsWhenDisabled = true
Display.Status = Status

function Status.new(ctx, parent, options)
	local self = setmetatable(Control.new(ctx, parent, options), Status)
	self:SetValue(options.Value or "Idle", options.Kind)
	return self
end

function Status:SetValue(text: string, kind: string?)
	if self.badge then
		self.badge:Destroy()
	end
	self.text, self.kind = text, kind or self.kind
	self.badge = Display.badge(text, self.kind)
	self.badge.Parent = self.widget
end

function Status:GetValue()
	return self.text
end

function Status:stateText()
	return self.text
end

-- Progress bar: Value 0..1 or nil for an indeterminate shimmer.
local Progress = Control.extend("Progress")
Progress.dimsWhenDisabled = true
Display.Progress = Progress

function Progress.new(ctx, parent, options)
	local self = setmetatable(Control.new(ctx, parent, options), Progress)

	self.percent = Factory.text({
		Size = UDim2.fromOffset(40, 18),
		Typography = "Description",
		TextXAlignment = Enum.TextXAlignment.Right,
		LayoutOrder = 1,
		Parent = self.widget,
		Theme = { TextColor3 = "TextSecondary" },
	})
	local rail = Factory.new("Frame", {
		Size = UDim2.fromOffset(options.Width or 150, 4),
		LayoutOrder = 2,
		ClipsDescendants = true,
		Parent = self.widget,
		Theme = { BackgroundColor3 = "SurfaceActive" },
	}, { Factory.corner(2) })
	self.fill = Factory.new("Frame", {
		Size = UDim2.fromScale(0, 1),
		Parent = rail,
		Theme = { BackgroundColor3 = options.Color or "Accent" },
	}, { Factory.corner(2) })
	self:SetValue(options.Value)
	return self
end

function Progress:SetValue(value: number?)
	if self.stopShimmer then
		self.stopShimmer()
		self.stopShimmer = nil
	end
	self.value = value
	if value == nil then
		self.percent.Text = ""
		self.fill.Size = UDim2.fromScale(0.3, 1)
		self.fill.Position = UDim2.fromScale(-0.3, 0)
		local tween = game:GetService("TweenService"):Create(
			self.fill,
			TweenInfo.new(1.1, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1),
			{ Position = UDim2.fromScale(1, 0) }
		)
		if not Animations.reducedMotion then
			tween:Play()
		end
		self.stopShimmer = function()
			tween:Cancel()
			self.fill.Position = UDim2.new()
		end
		self.cleanup:add(self.stopShimmer)
		return
	end
	local alpha = math.clamp(value, 0, 1)
	self.percent.Text = `{math.round(alpha * 100)}%`
	self.fill.Position = UDim2.new()
	Animations.tween(self.fill, { Size = UDim2.fromScale(alpha, 1) }, Theme.Motion.Toggle)
end

function Progress:GetValue()
	return self.value
end

function Progress:stateText()
	return if self.value then `{math.round(self.value * 100)}%` else nil
end

-- Image preview or animated sprite sheet.
local Image = Control.extend("Image")
Display.Image = Image

function Image.new(ctx, parent, options)
	local self = setmetatable(Control.new(ctx, parent, options, true), Image)
	local height = options.Height or 140

	local frame = Factory.new("Frame", {
		Size = UDim2.new(1, 0, 0, height),
		ClipsDescendants = true,
		Parent = self.widget,
		Theme = { BackgroundColor3 = "Background" },
	}, { Factory.corner("MD") })

	if options.Columns and options.Frames then
		self.animation = AnimatedImage.new({
			Image = options.Image,
			FrameSize = options.FrameSize,
			Columns = options.Columns,
			Frames = options.Frames,
			FPS = options.FPS,
			Loop = options.Loop,
			Autoplay = options.Autoplay,
			Speed = options.Speed,
			Size = UDim2.fromScale(1, 1),
		})
		self.animation.Instance.Parent = frame
		self.cleanup:add(self.animation)
	else
		Factory.new("ImageLabel", {
			Size = UDim2.fromScale(1, 1),
			BackgroundTransparency = 1,
			Image = options.Image or "",
			ScaleType = options.ScaleType or Enum.ScaleType.Fit,
			Parent = frame,
		})
	end
	return self
end

function Image:Play()
	if self.animation then
		self.animation:Play()
	end
end

function Image:Pause()
	if self.animation then
		self.animation:Pause()
	end
end

function Image:GetValue()
	return self.options.Image
end

-- Tooltip: hover a GuiObject to show text in the overlay layer.
function Display.tooltip(popups, target: GuiObject, text: string): () -> ()
	local open
	local token = 0
	local enter = target.MouseEnter:Connect(function()
		token += 1
		local mine = token
		task.delay(0.45, function()
			if mine ~= token or open or not target:IsDescendantOf(game) then
				return
			end
			local tip = Factory.new("Frame", {
				Size = UDim2.fromOffset(0, 24),
				AutomaticSize = Enum.AutomaticSize.X,
				BackgroundTransparency = Theme.Glass.Overlay,
				Theme = { BackgroundColor3 = "SurfaceActive" },
			}, {
				Factory.corner("SM"),
				Factory.stroke("PaletteBorder"),
				Factory.padding(0, 8),
				Factory.new("UISizeConstraint", { MaxSize = Vector2.new(260, 24) }),
			})
			Factory.text({
				Text = text,
				Typography = "Hint",
				Size = UDim2.fromScale(0, 1),
				AutomaticSize = Enum.AutomaticSize.X,
				Parent = tip,
			})
			open = popups:open({
				content = tip,
				anchor = target,
				gap = 6,
				shadow = "Small",
				radius = 6,
				onClose = function()
					open = nil
				end,
			})
		end)
	end)
	local leave = target.MouseLeave:Connect(function()
		token += 1
		if open then
			open.close()
		end
	end)
	return function()
		enter:Disconnect()
		leave:Disconnect()
		if open then
			open.close()
		end
	end
end

-- Icon button used in headers and toolbars. Disable it with button.Interactable = false.
function Display.iconButton(icon: any, size: number?, callback: (() -> ())?): TextButton
	local box = size or 26
	local button = Factory.button({
		Name = if type(icon) == "string" then icon else "IconButton",
		Size = UDim2.fromOffset(box, box),
		BackgroundTransparency = 1,
		Theme = { BackgroundColor3 = "SurfaceHover" },
	}, { Factory.corner("SM") })
	local glyph = Icons.create(icon, math.round(box * 0.62), {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Parent = button,
	})
	Interact.fill(button, Interact.Looks.Quiet)
	if type(icon) == "string" then
		-- The glyph is created in its resting tint, so only later state changes repaint it.
		Interact.watch(button, function(state, changed)
			if changed then
				Icons.tint(glyph, if state == "Disabled" then "TextDisabled" elseif state == "Idle" then "TextSecondary" else "TextPrimary")
			end
		end)
	end
	if callback then
		button.Activated:Connect(function()
			Util.safeCall(callback)
		end)
	end
	return button
end

return Display

end

-- Components/Dropdown
loaders[nodes["Components/Dropdown"]] = function(script, require)
local Core = script.Parent.Parent.Core
local Overlays = script.Parent.Parent.Overlays
local Theme = require(Core.Theme)
local Factory = require(Core.Factory)
local Animations = require(Core.Animations)
local Icons = require(Core.Icons)
local Input = require(Core.Input)
local Interact = require(Core.Interact)
local PopupManager = require(Overlays.PopupManager)
local Control = require(script.Parent.Control)

local ROW = 30
local MAX_ROWS = 8
-- A multi-select field names up to this many choices, then switches to a count.
local MAX_NAMED = 2

local Dropdown = Control.extend("Dropdown")
Dropdown.dimsWhenDisabled = true

local function label(option: any): string
	return if type(option) == "table" then option.Label or tostring(option.Value) else tostring(option)
end

local function valueOf(option: any): any
	return if type(option) == "table" then option.Value else option
end

function Dropdown.new(ctx, parent, options)
	local compact = options._CompactGrid == true
	local self = setmetatable(Control.new(ctx, parent, options, compact), Dropdown)
	self.items = options.Options or {}
	self.multi = options.Multi == true
	if compact then
		self.Instance.AutomaticSize = Enum.AutomaticSize.None
		self.Instance.Size = UDim2.new(1, 0, 0, 54)
		self.Instance:FindFirstChildOfClass("UIListLayout").Padding = UDim.new(0, 6)
		self.widget.AutomaticSize = Enum.AutomaticSize.None
		self.widget.Size = UDim2.new(1, 0, 0, 32)
		if self.titleLabel then
			self.titleLabel.Size = UDim2.new(1, 0, 0, 16)
			self.titleLabel.FontFace = Theme.Typography.Label.FontFace
			self.titleLabel.TextSize = Theme.Typography.Label.TextSize
			Theme.bind(self.titleLabel, { TextColor3 = "TextSecondary" })
			self.descriptionLabel.Visible = false
		end
	end

	local field = Factory.button({
		Name = "Field",
		Size = if compact then UDim2.new(1, 0, 0, 32) else UDim2.fromOffset(options.Width or 160, 28),
		BackgroundTransparency = 0,
		LayoutOrder = 1,
		Parent = self.widget,
		Theme = { BackgroundColor3 = "SurfaceActive" },
	}, {
		Factory.corner("MD"),
		Factory.padding(0, 8, 0, 10),
	})
	self.field = field

	self.valueLabel = Factory.text({
		Size = UDim2.new(1, -20, 1, 0),
		Parent = field,
	})

	-- Turns over while the menu is open.
	self.chevron = Icons.create("down", 16, {
		Name = "Chevron",
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.fromScale(1, 0.5),
		Parent = field,
	})

	Interact.fill(field, Interact.Looks.Control, self.cleanup)

	local default = options.Default
	if self.multi then
		default = if type(default) == "table" then table.clone(default) else {}
	elseif default == nil and self.items[1] ~= nil then
		default = valueOf(self.items[1])
	end
	self:bind(default, function()
		self:_renderValue()
		if self.renderList then
			self.renderList()
		end
	end)

	self.cleanup:connect(field.Activated, function()
		if self.popup then
			self:Close()
		elseif not self.disabled then
			self:Open()
		end
	end)
	self.cleanup:add(function()
		self:Close()
	end)

	self:register("dropdown select")
	return self
end

function Dropdown:_isSelected(value: any): boolean
	local current = self:GetValue()
	if self.multi then
		return table.find(current, value) ~= nil
	end
	return current == value
end

function Dropdown:_renderValue()
	local text = self:stateText()
	-- A long comma list would be cut off mid-word, so the field counts instead.
	if text and self.multi and #self:GetValue() > MAX_NAMED then
		text = `{#self:GetValue()} selected`
	end
	self.valueLabel.Text = text or self.options.Placeholder or "Select"
	Theme.bind(self.valueLabel, { TextColor3 = if text then "TextPrimary" else "TextMuted" })
end

function Dropdown:stateText(): string?
	local current = self:GetValue()
	if self.multi then
		if #current == 0 then
			return nil
		end
		local names = {}
		for _, item in self.items do
			if table.find(current, valueOf(item)) then
				table.insert(names, label(item))
			end
		end
		return table.concat(names, ", ")
	end
	for _, item in self.items do
		if valueOf(item) == current then
			return label(item)
		end
	end
	return if current ~= nil then tostring(current) else nil
end

function Dropdown:normalize(value)
	if self.multi then
		local out = {}
		for _, v in if type(value) == "table" then value else { value } do
			if not table.find(out, v) then
				table.insert(out, v)
			end
		end
		return out
	end
	return value
end

function Dropdown:_choose(item: any)
	local value = valueOf(item)
	if self.multi then
		local current = table.clone(self:GetValue())
		local index = table.find(current, value)
		if index then
			table.remove(current, index)
		else
			table.insert(current, value)
		end
		self:SetValue(current)
	else
		self:SetValue(value)
		self:Close()
	end
end

function Dropdown:Open()
	if self.popup then
		return
	end
	local options = self.options
	local searchable = options.Searchable == true or #self.items > 10
	local width = math.max(self.field.AbsoluteSize.X / self.ctx.popups.scale, if options._CompactGrid then 1 else 200)
	local surface = PopupManager.surface(width, { Name = "DropdownMenu" })
	Factory.list(0).Parent = surface

	local query
	if searchable then
		local bar = Factory.new("Frame", {
			Size = UDim2.new(1, 0, 0, 38),
			BackgroundTransparency = 1,
			LayoutOrder = 1,
			Parent = surface,
		}, { Factory.padding(0, 12) })
		query = Factory.text({
			ClassName = "TextBox",
			Size = UDim2.fromScale(1, 1),
			Text = "",
			PlaceholderText = "Search options...",
			ClearTextOnFocus = false,
			TextTruncate = Enum.TextTruncate.None,
			Parent = bar,
			Theme = { PlaceholderColor3 = "TextMuted" },
		})
		Factory.new("Frame", {
			Size = UDim2.new(1, 0, 0, 1),
			LayoutOrder = 2,
			Parent = surface,
			Theme = { BackgroundColor3 = "Border" },
		})
	end

	local list = Factory.new("ScrollingFrame", {
		Size = UDim2.new(1, 0, 0, ROW),
		BackgroundTransparency = 1,
		CanvasSize = UDim2.new(),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		ScrollBarThickness = 3,
		ScrollingDirection = Enum.ScrollingDirection.Y,
		LayoutOrder = 3,
		Parent = surface,
		Theme = { ScrollBarImageColor3 = "Border" },
	}, {
		Factory.list(2),
		Factory.padding(6),
	})

	local rows, shown = {}, {}
	local selected = 1

	local function highlight(index: number)
		selected = index
		for i, row in rows do
			if row:IsA("TextButton") then
				Animations.tween(row, { BackgroundTransparency = if i == index then 0 else 1 }, Theme.Motion.Hover)
			end
		end
		-- Keep the highlighted row visible. Absolute values are on-screen pixels; CanvasPosition is unscaled.
		local row = rows[index]
		if row then
			local ratio = self.ctx.popups.scale
			local rowTop = (row.AbsolutePosition.Y - list.AbsolutePosition.Y) / ratio
			local rowBottom = rowTop + row.AbsoluteSize.Y / ratio
			local view = list.AbsoluteWindowSize.Y / ratio
			if rowTop < 0 then
				list.CanvasPosition -= Vector2.new(0, -rowTop + 6)
			elseif rowBottom > view then
				list.CanvasPosition += Vector2.new(0, rowBottom - view + 6)
			end
		end
	end

	local function render()
		for _, row in rows do
			row:Destroy()
		end
		table.clear(rows)
		table.clear(shown)

		local text = if query then string.lower(query.Text) else ""
		for _, item in self.items do
			if text == "" or string.find(string.lower(label(item)), text, 1, true) then
				table.insert(shown, item)
			end
		end

		for i, item in shown do
			local row = Factory.button({
				Size = UDim2.new(1, 0, 0, ROW),
				BackgroundTransparency = 1,
				LayoutOrder = i,
				Parent = list,
				Theme = { BackgroundColor3 = "PaletteSelected" },
			}, {
				Factory.corner("SM"),
				Factory.padding(0, 10),
			})
			Factory.text({
				Text = label(item),
				Size = UDim2.new(1, -22, 1, 0),
				Parent = row,
			})
			if self:_isSelected(valueOf(item)) then
				Icons.create({ Icon = "check", Color = "Accent" }, 16, {
					AnchorPoint = Vector2.new(1, 0.5),
					Position = UDim2.fromScale(1, 0.5),
					Parent = row,
				})
			end
			row.MouseEnter:Connect(function()
				highlight(i)
			end)
			row.Activated:Connect(function()
				self:_choose(item)
			end)
			rows[i] = row
		end

		if #shown == 0 then
			rows[1] = Factory.text({
				Text = "No matching options",
				Size = UDim2.new(1, 0, 0, ROW),
				Parent = list,
				Theme = { TextColor3 = "TextMuted" },
			}, { Factory.padding(0, 10) })
		end

		list.Size = UDim2.new(1, 0, 0, math.min(math.max(#shown, 1), MAX_ROWS) * (ROW + 2) + 10)
		highlight(math.clamp(selected, 1, math.max(#shown, 1)))
	end
	self.renderList = render

	for i, item in self.items do
		if self:_isSelected(valueOf(item)) then
			selected = i
			break
		end
	end
	render()

	local stopKeys = Input.listen(function(input)
		if input.KeyCode == Enum.KeyCode.Down then
			highlight(math.min(selected + 1, #shown))
			return true
		elseif input.KeyCode == Enum.KeyCode.Up then
			highlight(math.max(selected - 1, 1))
			return true
		elseif input.KeyCode == Enum.KeyCode.Return or input.KeyCode == Enum.KeyCode.KeypadEnter then
			if shown[selected] then
				self:_choose(shown[selected])
			end
			if self.multi and query then
				task.defer(function()
					if query.Parent then
						query:CaptureFocus()
					end
				end)
			end
			return true
		end
		return false
	end)

	if query then
		query:GetPropertyChangedSignal("Text"):Connect(function()
			selected = 1
			render()
		end)
		task.defer(function()
			if query.Parent then
				query:CaptureFocus()
			end
		end)
	end

	local followWidth
	if options._CompactGrid then
		followWidth = self.field:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
			surface.Size = UDim2.fromOffset(math.max(1, math.round(self.field.AbsoluteSize.X / self.ctx.popups.scale)), 0)
		end)
	end
	Animations.tween(self.chevron, { Rotation = 180 }, Theme.Motion.Dropdown)
	self.popup = self.ctx.popups:open({
		content = surface,
		anchor = self.field,
		align = "right",
		onClose = function()
			if followWidth then followWidth:Disconnect() end
			stopKeys()
			self.popup = nil
			self.renderList = nil
			Animations.tween(self.chevron, { Rotation = 0 }, Theme.Motion.Dropdown)
		end,
	})
end

function Dropdown:Close()
	if self.popup then
		self.popup.close()
	end
end

function Dropdown:SetOptions(items: { any }, keepValue: boolean?)
	self.items = items
	if not keepValue then
		if self.multi then
			local kept = {}
			for _, value in self:GetValue() do
				for _, item in items do
					if valueOf(item) == value then
						table.insert(kept, value)
					end
				end
			end
			self:SetValue(kept)
		else
			local found = false
			for _, item in items do
				if valueOf(item) == self:GetValue() then
					found = true
				end
			end
			if not found then
				self:SetValue(if items[1] ~= nil then valueOf(items[1]) else nil)
			end
		end
	end
	self:_renderValue()
	if self.renderList then
		self.renderList()
	end
end

function Dropdown:GetOptions()
	return self.items
end

return Dropdown

end

-- Components/Input
loaders[nodes["Components/Input"]] = function(script, require)
local Core = script.Parent.Parent.Core
local Theme = require(Core.Theme)
local Factory = require(Core.Factory)
local Animations = require(Core.Animations)
local Icons = require(Core.Icons)
local Util = require(Core.Util)
local Control = require(script.Parent.Control)

local TextInput = Control.extend("Input")
TextInput.dimsWhenDisabled = true

function TextInput.new(ctx, parent, options)
	local self = setmetatable(Control.new(ctx, parent, options), TextInput)

	local box = Factory.new("Frame", {
		Name = "Box",
		Size = UDim2.fromOffset(options.Width or 190, 28),
		LayoutOrder = 1,
		Parent = self.widget,
		Theme = { BackgroundColor3 = "SurfaceActive" },
	}, {
		Factory.corner("MD"),
		Factory.padding(0, 6, 0, 10),
	})
	-- One outline tells the whole story: faint on hover, accent while typing, red while the value is rejected.
	local stroke = Factory.stroke("Border", 1)
	stroke.Parent = box
	local hovered, focused = false, false
	local function outline()
		local invalid = self.error ~= nil and self.error.Visible
		Theme.bind(stroke, { Color = if invalid then "Danger" elseif focused then "Accent" else "Border" })
		Animations.tween(stroke, {
			Transparency = if invalid or focused then 0.15 elseif hovered then 0.2 else 1,
		}, Theme.Motion.Hover)
	end
	self.outline = outline
	self.cleanup:connect(box.MouseEnter, function()
		hovered = true
		outline()
	end)
	self.cleanup:connect(box.MouseLeave, function()
		hovered = false
		outline()
	end)

	local field = Factory.text({
		ClassName = "TextBox",
		Size = UDim2.new(1, if options.Clearable == false then 0 else -22, 1, 0),
		Text = "",
		PlaceholderText = options.Placeholder or "",
		ClearTextOnFocus = false,
		TextTruncate = Enum.TextTruncate.None,
		ClipsDescendants = true,
		Parent = box,
		Theme = { PlaceholderColor3 = "TextMuted" },
	})
	self.field = field

	local clear
	if options.Clearable ~= false then
		clear = Factory.button({
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.fromScale(1, 0.5),
			Size = UDim2.fromOffset(18, 18),
			Visible = false,
			Parent = box,
		})
		Icons.create({ Icon = "x", Color = "TextMuted" }, 14, {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Parent = clear,
		})
		self.cleanup:connect(clear.Activated, function()
			field.Text = ""
			self:_commit("")
		end)
	end

	self.error = Factory.text({
		Typography = "Description",
		Size = UDim2.fromOffset(190, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		TextWrapped = true,
		Visible = false,
		LayoutOrder = 2,
		Parent = self.widget,
		Theme = { TextColor3 = "Danger" },
	})
	self.widget:FindFirstChildOfClass("UIListLayout").FillDirection = Enum.FillDirection.Vertical
	self.widget:FindFirstChildOfClass("UIListLayout").Padding = UDim.new(0, 4)

	self:bind(options.Default or "", function(value)
		if not field:IsFocused() then
			field.Text = value
		end
		if clear then
			clear.Visible = value ~= ""
		end
	end)

	self.cleanup:connect(field.Focused, function()
		focused = true
		outline()
	end)
	self.cleanup:connect(field:GetPropertyChangedSignal("Text"), function()
		if clear then
			clear.Visible = field.Text ~= ""
		end
		if options.Live then
			self:_commit(field.Text)
		end
	end)
	self.cleanup:connect(field.FocusLost, function(enter)
		focused = false
		if enter or not options.SubmitOnEnter then
			self:_commit(field.Text)
		else
			field.Text = self:GetValue()
		end
		if enter then
			Util.safeCall(options.OnSubmit, self:GetValue())
		end
		outline()
	end)

	self:register("input text")
	return self
end

function TextInput:_commit(text: string)
	local validate = self.options.Validate
	if validate then
		local ok, result = pcall(validate, text)
		local message = if ok then (if result == true or result == nil then nil else (if type(result) == "string" then result else "Invalid value")) else "Invalid value"
		self.error.Text = message or ""
		self.error.Visible = message ~= nil
		self.outline()
		if message then
			return
		end
	end
	self:SetValue(text)
end

function TextInput:normalize(value)
	return tostring(value or "")
end

function TextInput:stateText()
	local value = self:GetValue()
	return if value ~= "" then value else nil
end

function TextInput:Focus()
	self.field:CaptureFocus()
end

return TextInput

end

-- Components/Keybind
loaders[nodes["Components/Keybind"]] = function(script, require)
local Core = script.Parent.Parent.Core
local Theme = require(Core.Theme)
local Factory = require(Core.Factory)
local Animations = require(Core.Animations)
local Input = require(Core.Input)
local Interact = require(Core.Interact)
local Util = require(Core.Util)
local Control = require(script.Parent.Control)

local IGNORED = {
	[Enum.KeyCode.Unknown] = true,
	[Enum.KeyCode.Escape] = true,
	[Enum.KeyCode.Backspace] = true,
	[Enum.KeyCode.Delete] = true,
}

local Keybind = Control.extend("Keybind")
Keybind.dimsWhenDisabled = true

function Keybind.new(ctx, parent, options)
	local self = setmetatable(Control.new(ctx, parent, options), Keybind)
	self.listening = false

	local chip = Factory.button({
		Name = "Key",
		Size = UDim2.fromOffset(0, 26),
		AutomaticSize = Enum.AutomaticSize.X,
		BackgroundTransparency = 0,
		LayoutOrder = 1,
		Parent = self.widget,
		Theme = { BackgroundColor3 = "SurfaceActive" },
	}, {
		Factory.corner("MD"),
		Factory.padding(0, 10),
		Factory.new("UISizeConstraint", { MinSize = Vector2.new(54, 26) }),
	})
	self.chip = chip
	Interact.fill(chip, Interact.Looks.Control, self.cleanup)
	-- Lit and breathing while the control waits for a key.
	self.ring = Factory.stroke("Accent", 1)
	self.ring.Parent = chip
	self.cleanup:add(function()
		if self.stopPulse then
			self.stopPulse()
		end
	end)

	self.chipLabel = Factory.text({
		Size = UDim2.fromScale(1, 1),
		AutomaticSize = Enum.AutomaticSize.X,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextTruncate = Enum.TextTruncate.None,
		Parent = chip,
	})

	local default = options.Default
	if typeof(default) ~= "EnumItem" then
		default = Enum.KeyCode.Unknown
	end
	self:bind(default, function()
		self:_render()
	end)

	self.cleanup:connect(chip.Activated, function()
		if not self.disabled then
			self:_listen(not self.listening)
		end
	end)

	self.cleanup:add(Input.listen(function(input, processed)
		if self.listening then
			if input.UserInputType ~= Enum.UserInputType.Keyboard then
				if Input.isPointer(input) and not Input.inside(self.chip, Input.position(input)) then
					self:_listen(false)
				end
				return false
			end
			local key = input.KeyCode
			if key == Enum.KeyCode.Escape then
				self:_listen(false)
			elseif key == Enum.KeyCode.Backspace or key == Enum.KeyCode.Delete then
				self:_listen(false)
				self:SetValue(Enum.KeyCode.Unknown)
			elseif not IGNORED[key] then
				local reserved = ctx.isReserved and ctx.isReserved(key, self)
				if reserved then
					ctx.notify({ Title = "Key unavailable", Content = `{Input.keyName(key)} is used by {reserved}.`, Kind = "warning" })
				else
					self:_listen(false)
					self:SetValue(key)
				end
			end
			return true
		end

		local key = self:GetValue()
		if not processed and key ~= Enum.KeyCode.Unknown and input.KeyCode == key and options.OnPress then
			Util.safeCall(options.OnPress, key)
		end
		return false
	end))

	self:register("keybind key shortcut")
	return self
end

function Keybind:_listen(on: boolean)
	self.listening = on
	if self.stopPulse then
		self.stopPulse()
		self.stopPulse = nil
	end
	if on then
		-- The loop breathes away from the value it starts at, so settle on the lit ring first.
		Animations.tween(self.ring, { Transparency = 0.1 })
		self.stopPulse = Animations.loop(self.ring, { Transparency = 0.65 }, 0.7)
	else
		Animations.tween(self.ring, { Transparency = 1 }, Theme.Motion.Hover)
	end
	self:_render()
end

function Keybind:_render()
	local key = self:GetValue()
	if self.listening then
		self.chipLabel.Text = "Press a key"
		Theme.bind(self.chipLabel, { TextColor3 = "Accent" })
	else
		self.chipLabel.Text = if key == Enum.KeyCode.Unknown then "None" else Input.keyName(key)
		Theme.bind(self.chipLabel, { TextColor3 = if key == Enum.KeyCode.Unknown then "TextMuted" else "TextPrimary" })
	end
end

function Keybind:normalize(value)
	if typeof(value) == "EnumItem" then
		return value
	end
	if type(value) == "string" then
		local ok, item = pcall(function()
			return Enum.KeyCode[value]
		end)
		if ok then
			return item
		end
	end
	return Enum.KeyCode.Unknown
end

function Keybind:stateText()
	local key = self:GetValue()
	return if key == Enum.KeyCode.Unknown then nil else Input.keyName(key)
end

return Keybind

end

-- Components/Primitives
loaders[nodes["Components/Primitives"]] = function(script, require)
local Core = script.Parent.Parent.Core
local Theme = require(Core.Theme)
local Factory = require(Core.Factory)
local Animations = require(Core.Animations)
local Icons = require(Core.Icons)
local Interact = require(Core.Interact)
local Util = require(Core.Util)
local PopupManager = require(script.Parent.Parent.Overlays.PopupManager)

-- Building blocks shared by the feature workspaces (Auto Play and the like), so a segmented control,
-- stepper, search field, menu or panel looks and behaves the same on every page.
local Primitives = {}

Primitives.HEIGHT = 28

local QUIET_ON_FILL = {
	Idle = { "ControlHover", 1 },
	Hover = { "ControlHover", 0 },
	Press = { "ControlPress", 0 },
	Disabled = { "ControlHover", 1 },
}

local MENU_ROW = {
	Idle = { "PaletteSelected", 1 },
	Hover = { "PaletteSelected", 0 },
	Press = { "SurfaceActive", 0 },
	Disabled = { "PaletteSelected", 1 },
}

local function glyphTint(state: string): string
	return if state == "Disabled" then "TextDisabled" elseif state == "Idle" then "TextSecondary" else "TextPrimary"
end

-- A bordered content panel. glass: frosted over an Acrylic window and edged by the glass rim, like section groups.
function Primitives.panel(props: { [string]: any }?, glass: boolean?): Frame
	local merged = { BackgroundTransparency = if glass then Theme.Glass.Pane else 0.04, Theme = { BackgroundColor3 = "Surface" } }
	for key, value in props or {} do
		merged[key] = value
	end
	return Factory.new("Frame", merged, { Factory.corner("LG"), if glass then Factory.rim() else Factory.stroke("Border", 0.55) })
end

export type SegmentedOptions = {
	Options: { { Id: any, Label: string, Icon: string? } },
	Value: any?,
	Height: number?,
	Name: string?,
	Fill: any?, -- token of the sliding selection
	OnChanged: ((any) -> ())?,
}

-- Mutually exclusive choices with a selection that slides between equal-width segments.
-- Returns { Instance, Set(id, silent?), Get(), SetEnabled(id, enabled) }.
function Primitives.segmented(options: SegmentedOptions)
	local items = options.Options
	local count = math.max(1, #items)
	local height = options.Height or 32

	local root = Factory.new("Frame", {
		Name = options.Name or "Segmented",
		Size = UDim2.new(1, 0, 0, height),
		BackgroundTransparency = 0.35,
		Theme = { BackgroundColor3 = "SurfaceActive" },
	}, { Factory.corner("MD") })
	root:SetAttribute("NoWindowDrag", true)

	local pill = Factory.new("Frame", {
		Name = "Selection",
		Position = UDim2.new(0, 2, 0, 2),
		Size = UDim2.new(1 / count, -4, 1, -4),
		Visible = false,
		Parent = root,
		Theme = { BackgroundColor3 = options.Fill or "ControlHover" },
	}, { Factory.corner("SM") })

	local api = { Instance = root }
	local segments = {}
	local value

	local function paint(animate: boolean)
		local index
		for i, item in items do
			if item.Id == value then
				index = i
			end
		end
		if index then
			local goal = { Position = UDim2.new((index - 1) / count, 2, 0, 2) }
			-- The first placement snaps; after that the selection glides.
			Animations.tween(pill, goal, if animate and pill.Visible then Theme.Motion.Select else nil)
		end
		pill.Visible = index ~= nil
		for i, segment in segments do
			segment.active = i == index
			segment.paint(animate)
		end
	end

	for i, item in items do
		local button = Factory.button({
			Name = tostring(item.Id),
			Position = UDim2.new((i - 1) / count, 0, 0, 0),
			Size = UDim2.new(1 / count, 0, 1, 0),
			ZIndex = 2,
			Parent = root,
		}, {
			Factory.padding(0, 8),
			Factory.list(6, true, { HorizontalAlignment = Enum.HorizontalAlignment.Center }),
		})
		local icon
		if item.Icon then
			icon = Icons.create({ Icon = item.Icon, Color = "TextSecondary" }, 15, { LayoutOrder = 1, Parent = button })
		end
		local label = Factory.text({
			Name = "Label",
			Text = item.Label,
			Size = UDim2.fromOffset(0, height),
			AutomaticSize = Enum.AutomaticSize.X,
			TextXAlignment = Enum.TextXAlignment.Center,
			LayoutOrder = 2,
			Parent = button,
			Theme = { TextColor3 = "TextSecondary" },
		}, { Factory.new("UIFlexItem", { FlexMode = Enum.UIFlexMode.Shrink }) })

		local segment = { button = button, active = false, state = "Idle" }
		function segment.paint(animate: boolean)
			local token = if segment.state == "Disabled" then "TextDisabled"
				elseif segment.active or segment.state ~= "Idle" then "TextPrimary"
				else "TextSecondary"
			Interact.recolor(label, { TextColor3 = token }, if animate then Theme.Motion.Hover else nil)
			if icon and animate then
				Icons.tint(icon, token)
			end
		end
		Interact.watch(button, function(state, animate)
			segment.state = state
			segment.paint(animate)
		end)
		button.Activated:Connect(function()
			api.Set(item.Id)
		end)
		segments[i] = segment
	end

	function api.Set(id: any, silent: boolean?)
		if value == id then
			return
		end
		value = id
		paint(true)
		if not silent then
			Util.safeCall(options.OnChanged, id)
		end
	end

	function api.Get(): any
		return value
	end

	function api.SetEnabled(id: any, enabled: boolean)
		for i, item in items do
			if item.Id == id then
				segments[i].button.Interactable = enabled
			end
		end
	end

	value = if options.Value ~= nil then options.Value else (items[1] and items[1].Id)
	paint(false)
	return api
end

export type StepperOptions = {
	Value: number?,
	Min: number?,
	Max: number?,
	Step: number?,
	Width: number?,
	Height: number?,
	OnChanged: ((number) -> ())?,
}

-- Number field with - and + buttons. The buttons fade at the ends of the range.
-- Returns { Instance, Field, Minus, Plus, Set(value, silent?), Get(), SetRange(min, max), SetDisabled(disabled) }.
function Primitives.stepper(options: StepperOptions)
	local min, max = options.Min or 1, options.Max or 99
	local step = options.Step or 1
	local height = options.Height or Primitives.HEIGHT

	local root = Factory.new("Frame", {
		Name = "Stepper",
		Size = UDim2.fromOffset(options.Width or 104, height),
		Theme = { BackgroundColor3 = "SurfaceActive" },
	}, { Factory.corner("MD") })
	root:SetAttribute("NoWindowDrag", true)

	local function side(name: string, icon: string, alignment: number): TextButton
		local button = Factory.button({
			Name = name,
			AnchorPoint = Vector2.new(alignment, 0),
			Position = UDim2.fromScale(alignment, 0),
			Size = UDim2.fromOffset(height, height),
			Parent = root,
			Theme = { BackgroundColor3 = "ControlHover" },
		}, { Factory.corner("MD") })
		local glyph = Icons.create({ Icon = icon, Color = "TextSecondary" }, 14, {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Parent = button,
		})
		Interact.fill(button, QUIET_ON_FILL)
		Interact.watch(button, function(state, changed)
			if changed then
				Icons.tint(glyph, glyphTint(state))
			end
		end)
		return button
	end
	local minus = side("Minus", "minus", 0)
	local plus = side("Plus", "plus-small", 1)

	local field = Factory.text({
		ClassName = "TextBox",
		Name = "Value",
		Position = UDim2.fromOffset(height, 0),
		Size = UDim2.new(1, -height * 2, 1, 0),
		Text = "",
		TextXAlignment = Enum.TextXAlignment.Center,
		ClearTextOnFocus = false,
		TextTruncate = Enum.TextTruncate.None,
		Parent = root,
	})

	local api = { Instance = root, Field = field, Minus = minus, Plus = plus, disabled = false }
	local value = min

	local function render()
		-- Formatted to the step's decimals, so 0.1 steps never show float noise like 0.30000000000000004.
		field.Text = Util.format(value, step)
		minus.Interactable = not api.disabled and value > min
		plus.Interactable = not api.disabled and value < max
	end

	local function snap(number: number): number
		return Util.snap(number, min, max, step)
	end

	function api.Set(new: any, silent: boolean?)
		local snapped = snap(tonumber(new) or value)
		if snapped == value then
			render()
			return
		end
		value = snapped
		render()
		if not silent then
			Util.safeCall(options.OnChanged, value)
		end
	end

	function api.Get(): number
		return value
	end

	function api.SetRange(newMin: number, newMax: number, silent: boolean?)
		min, max = newMin, math.max(newMin, newMax)
		local snapped = snap(value)
		if snapped ~= value then
			api.Set(snapped, silent)
		else
			render()
		end
	end

	function api.SetDisabled(disabled: boolean)
		api.disabled = disabled
		field.TextEditable = not disabled
		Theme.setTextDisabled(field, disabled)
		render()
	end

	minus.Activated:Connect(function()
		api.Set(value - step)
	end)
	plus.Activated:Connect(function()
		api.Set(value + step)
	end)
	field.FocusLost:Connect(function()
		api.Set(tonumber(field.Text) or value)
	end)

	value = snap(options.Value or min)
	render()
	return api
end

export type SearchOptions = {
	Placeholder: string?,
	Height: number?,
	Name: string?,
	OnChanged: ((string) -> ())?,
	OnSubmit: ((string) -> ())?,
}

-- Search field with a clear button and a focus ring.
-- Returns { Instance, Box, Set(text), Get(), Focus() }.
function Primitives.search(options: SearchOptions?)
	local config = options or {}
	local height = config.Height or Primitives.HEIGHT

	local root = Factory.new("Frame", {
		Name = config.Name or "Search",
		Size = UDim2.new(1, 0, 0, height),
		Theme = { BackgroundColor3 = "SurfaceActive" },
	}, { Factory.corner("MD") })
	root:SetAttribute("NoWindowDrag", true)
	local ring = Factory.stroke("Accent", 1)
	ring.Parent = root

	Icons.create({ Icon = "magnifying-glass", Color = "TextMuted" }, 14, {
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 9, 0.5, 0),
		Parent = root,
	})
	local box = Factory.text({
		ClassName = "TextBox",
		Name = "Query",
		Position = UDim2.fromOffset(30, 0),
		Size = UDim2.new(1, -58, 1, 0),
		Text = "",
		PlaceholderText = config.Placeholder or "Search",
		ClearTextOnFocus = false,
		TextTruncate = Enum.TextTruncate.None,
		ClipsDescendants = true,
		Parent = root,
		Theme = { PlaceholderColor3 = "TextMuted" },
	})
	local clear = Factory.button({
		Name = "Clear",
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -4, 0.5, 0),
		Size = UDim2.fromOffset(22, 22),
		Visible = false,
		Parent = root,
		Theme = { BackgroundColor3 = "ControlHover" },
	}, { Factory.round() })
	Icons.create({ Icon = "x", Color = "TextMuted" }, 13, {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Parent = clear,
	})
	Interact.fill(clear, QUIET_ON_FILL)

	local api = { Instance = root, Box = box }

	box.Focused:Connect(function()
		Animations.tween(ring, { Transparency = 0.2 }, Theme.Motion.Hover)
	end)
	box.FocusLost:Connect(function(enter)
		Animations.tween(ring, { Transparency = 1 }, Theme.Motion.Hover)
		if enter and config.OnSubmit then
			config.OnSubmit(box.Text)
		end
	end)
	box:GetPropertyChangedSignal("Text"):Connect(function()
		clear.Visible = box.Text ~= ""
		if config.OnChanged then
			config.OnChanged(box.Text)
		end
	end)
	clear.Activated:Connect(function()
		box.Text = ""
	end)

	function api.Set(text: string)
		box.Text = text
	end

	function api.Get(): string
		return box.Text
	end

	function api.Focus()
		box:CaptureFocus()
	end

	return api
end

export type MenuItem = {
	Text: string?,
	Name: string?,
	Icon: string?,
	Danger: boolean?,
	Disabled: boolean?,
	Checked: boolean?, -- shows a tick column; false keeps the column but hides the tick
	Divider: boolean?,
	Callback: (() -> ())?,
}

-- Small action menu anchored to a button. Choosing a row closes the menu, then runs its callback.
-- Returns the popup handle ({ close }).
function Primitives.menu(popups: any, anchor: GuiObject, items: { MenuItem }, options: { [string]: any }?)
	local config = options or {}
	local surface = PopupManager.surface(config.Width or 188, { Name = config.Name or "Menu" })
	Factory.list(2).Parent = surface
	Factory.padding(4).Parent = surface

	local popup
	for i, item in items do
		if item.Divider then
			Factory.new("Frame", {
				Name = "Divider",
				Size = UDim2.new(1, 0, 0, 1),
				BackgroundTransparency = 0.4,
				LayoutOrder = i,
				Parent = surface,
				Theme = { BackgroundColor3 = "PaletteDivider" },
			})
			continue
		end
		local row = Factory.button({
			Name = item.Name or item.Text or "Item",
			Size = UDim2.new(1, 0, 0, 30),
			LayoutOrder = i,
			Interactable = item.Disabled ~= true,
			Parent = surface,
			Theme = { BackgroundColor3 = "PaletteSelected" },
		}, { Factory.corner("SM") })
		local tone = if item.Disabled then "TextDisabled" elseif item.Danger then "Danger" else "TextPrimary"
		local inset = 10
		if item.Icon or item.Checked ~= nil then
			local glyph = Icons.create({
				Icon = if item.Checked ~= nil then "check" else item.Icon,
				Color = if item.Danger then "Danger" else "TextSecondary",
			}, 15, {
				AnchorPoint = Vector2.new(0, 0.5),
				Position = UDim2.new(0, 9, 0.5, 0),
				Parent = row,
			})
			if item.Checked == false then
				glyph.Visible = false
			end
			inset = 32
		end
		Factory.text({
			Name = "Label",
			Text = item.Text or "",
			Position = UDim2.fromOffset(inset, 0),
			Size = UDim2.new(1, -inset - 8, 1, 0),
			Parent = row,
			Theme = { TextColor3 = tone },
		})
		Interact.fill(row, MENU_ROW)
		row.Activated:Connect(function()
			if popup then
				popup.close()
			end
			Util.safeCall(item.Callback)
		end)
	end

	popup = popups:open({
		content = surface,
		anchor = anchor,
		align = config.Align or "right",
		gap = config.Gap or 6,
		onClose = config.OnClose,
	})
	return popup
end

return Primitives

end

-- Components/PrioritySelector
loaders[nodes["Components/PrioritySelector"]] = function(script, require)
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

end

-- Components/Segmented
loaders[nodes["Components/Segmented"]] = function(script, require)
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

end

-- Components/Slider
loaders[nodes["Components/Slider"]] = function(script, require)
local Core = script.Parent.Parent.Core
local Theme = require(Core.Theme)
local Factory = require(Core.Factory)
local Animations = require(Core.Animations)
local Input = require(Core.Input)
local Interact = require(Core.Interact)
local Util = require(Core.Util)
local Control = require(script.Parent.Control)

local TRACK_WIDTH = 150
-- The rail is 4px, but the whole 28px band is draggable.
local HIT_HEIGHT = 28
local THUMB, THUMB_HOVER, THUMB_ACTIVE = 16, 18, 20

local Slider = Control.extend("Slider")
Slider.dimsWhenDisabled = true

function Slider.new(ctx, parent, options)
	local min, max = options.Min or 0, options.Max or 100
	assert(max > min, "Slider Max must be greater than Min")
	local step = options.Step or 1
	local suffix = options.Suffix or ""

	local self = setmetatable(Control.new(ctx, parent, options), Slider)
	self.min, self.max, self.step = min, max, step

	-- Grows to fit long suffixes ("100 studs") instead of truncating them.
	local value = Factory.text({
		Name = "Value",
		TextXAlignment = Enum.TextXAlignment.Right,
		Size = UDim2.fromOffset(0, 20),
		AutomaticSize = Enum.AutomaticSize.X,
		TextTruncate = Enum.TextTruncate.None,
		LayoutOrder = 1,
		Parent = self.widget,
		Theme = { TextColor3 = "TextSecondary" },
	}, { Factory.new("UISizeConstraint", { MinSize = Vector2.new(36, 20) }) })

	local hit = Factory.button({
		Name = "Track",
		Size = UDim2.fromOffset(options.Width or TRACK_WIDTH, HIT_HEIGHT),
		LayoutOrder = 2,
		Parent = self.widget,
	})

	local rail = Factory.new("Frame", {
		Name = "Rail",
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.fromScale(0, 0.5),
		Size = UDim2.new(1, 0, 0, 4),
		Parent = hit,
		Theme = { BackgroundColor3 = "SurfaceActive" },
	}, { Factory.corner(2) })

	local fill = Factory.new("Frame", {
		Name = "Fill",
		Size = UDim2.fromScale(0, 1),
		Parent = rail,
		Theme = { BackgroundColor3 = options.Color or "Accent" },
	}, { Factory.corner(2) })

	local thumb = Factory.new("Frame", {
		Name = "Thumb",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0, 0.5),
		Size = UDim2.fromOffset(THUMB, THUMB),
		Parent = hit,
		Theme = { BackgroundColor3 = "Knob" },
	}, { Factory.round(), Factory.stroke("Shadow", 0.8) })
	self.thumb = thumb
	-- The thumb stays opaque when disabled (see SetDisabled); a see-through thumb would show the rail behind it.
	Interact.own(thumb)

	local dragging = false
	local function render(v: number)
		local alpha = (v - min) / (max - min)
		local duration = if dragging then nil else Theme.Motion.Toggle
		Animations.tween(fill, { Size = UDim2.fromScale(alpha, 1) }, duration)
		Animations.tween(thumb, { Position = UDim2.fromScale(alpha, 0.5) }, duration)
		value.Text = Util.format(v, step) .. suffix
	end

	local pointer = "Idle"
	local function sizeThumb(animate: boolean)
		local size = if dragging then THUMB_ACTIVE elseif pointer == "Hover" or pointer == "Press" then THUMB_HOVER else THUMB
		Animations.tween(thumb, { Size = UDim2.fromOffset(size, size) }, if animate then Theme.Motion.Hover else nil)
		Interact.recolor(value, { TextColor3 = if dragging then "TextPrimary" else "TextSecondary" }, if animate then Theme.Motion.Hover else nil)
	end

	self:bind(Util.snap(options.Default or min, min, max, step), render)

	local function fromPoint(point: Vector2)
		local alpha = math.clamp((point.X - hit.AbsolutePosition.X) / hit.AbsoluteSize.X, 0, 1)
		self:SetValue(min + alpha * (max - min))
	end

	Interact.watch(hit, function(state, animate)
		pointer = state
		sizeThumb(animate)
	end, self.cleanup)

	self.cleanup:connect(hit.InputBegan, function(input)
		if self.disabled or not Input.isPointer(input) then
			return
		end
		if self.stopDrag then self.stopDrag() end
		dragging = true
		sizeThumb(true)
		self.stopDrag = Input.drag(input, fromPoint, function()
			dragging = false
			self.stopDrag = nil
			sizeThumb(true)
		end)
	end)
	self.cleanup:add(function()
		if self.stopDrag then
			self.stopDrag()
		end
	end)

	self:register("slider number")
	return self
end

function Slider:SetDisabled(disabled: boolean)
	Control.SetDisabled(self, disabled)
	Theme.bind(self.thumb, { BackgroundColor3 = if disabled then "TextDisabled" else "Knob" })
end

function Slider:normalize(value)
	return Util.snap(tonumber(value) or self.min, self.min, self.max, self.step)
end

function Slider:stateText()
	return Util.format(self:GetValue(), self.step) .. (self.options.Suffix or "")
end

return Slider

end

-- Components/Stepper
loaders[nodes["Components/Stepper"]] = function(script, require)
local Core = script.Parent.Parent.Core
local Factory = require(Core.Factory)
local Util = require(Core.Util)
local Control = require(script.Parent.Control)
local Primitives = require(script.Parent.Primitives)

-- An exact number with - and + buttons, for counts where a slider is too coarse. The field also accepts typing.
local Stepper = Control.extend("Stepper")
Stepper.dimsWhenDisabled = true

function Stepper.new(ctx, parent, options)
	local min, max = options.Min or 0, options.Max or 10
	assert(type(min) == "number" and type(max) == "number" and max > min, "Stepper Max must be greater than Min")
	local step = options.Step or 1
	assert(type(step) == "number" and step > 0, "Stepper Step must be a positive number")
	local self = setmetatable(Control.new(ctx, parent, options), Stepper)
	self.min, self.max, self.step = min, max, step

	-- The flag is read first so the field starts at the saved value.
	local stepper
	self:bind(self:normalize(options.Default or min), function(value)
		if stepper then
			stepper.Set(value, true)
		end
	end)
	stepper = Primitives.stepper({
		Value = self:GetValue(),
		Min = min,
		Max = max,
		Step = step,
		Width = options.Width,
		OnChanged = function(value)
			self:SetValue(value)
		end,
	})
	stepper.Instance.LayoutOrder = 1
	stepper.Instance.Parent = self.widget
	self.stepper = stepper

	if options.Suffix then
		Factory.text({
			Name = "Suffix",
			Text = options.Suffix,
			Size = UDim2.fromOffset(0, 20),
			AutomaticSize = Enum.AutomaticSize.X,
			TextTruncate = Enum.TextTruncate.None,
			LayoutOrder = 2,
			Parent = self.widget,
			Theme = { TextColor3 = "TextSecondary" },
		})
	end

	self:register("stepper number count")
	return self
end

function Stepper:normalize(value)
	return Util.snap(tonumber(value) or self.min, self.min, self.max, self.step)
end

-- Control dims the row; the stepper also locks its buttons and field, and frees them by range when enabled.
function Stepper:SetDisabled(disabled: boolean)
	Control.SetDisabled(self, disabled)
	self.stepper.SetDisabled(disabled)
end

function Stepper:stateText(): string
	local suffix = if self.options.Suffix then ` {self.options.Suffix}` else ""
	return Util.format(self:GetValue(), self.step) .. suffix
end

return Stepper

end

-- Components/Toggle
loaders[nodes["Components/Toggle"]] = function(script, require)
local Core = script.Parent.Parent.Core
local Theme = require(Core.Theme)
local Factory = require(Core.Factory)
local Animations = require(Core.Animations)
local Interact = require(Core.Interact)
local Control = require(script.Parent.Control)

local WIDTH, HEIGHT, KNOB = 34, 20, 16
-- While held, the knob stretches toward the side it is about to travel to.
local STRETCH = 5

local Toggle = Control.extend("Toggle")

-- Bare switch, reused by card headers. Returns the button and a render(on) function.
function Toggle.switch(colors: { On: any?, Off: any? }?)
	local onToken = colors and colors.On or "Accent"
	local offToken = colors and colors.Off or "SwitchOff"

	local track = Factory.button({
		Name = "Switch",
		Size = UDim2.fromOffset(WIDTH, HEIGHT),
		BackgroundTransparency = 0,
		Theme = { BackgroundColor3 = offToken },
	}, { Factory.round() })

	local knob = Factory.new("Frame", {
		Name = "Knob",
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 2, 0.5, 0),
		Size = UDim2.fromOffset(KNOB, KNOB),
		Parent = track,
		Theme = { BackgroundColor3 = "Knob" },
	}, {
		Factory.round(),
		-- A hairline keeps the white knob readable on a light track.
		Factory.stroke("Shadow", 0.86),
	})

	Interact.own(knob)

	local value = false
	local first = true
	local state = "Idle"

	local function layout(duration: number?)
		local width = if state == "Press" then KNOB + STRETCH else KNOB
		Animations.tween(knob, {
			Size = UDim2.fromOffset(width, KNOB),
			Position = if value then UDim2.new(1, -width - 2, 0.5, 0) else UDim2.new(0, 2, 0.5, 0),
		}, duration, Enum.EasingStyle.Quart)
	end

	local function render(on: boolean)
		local duration = if first then nil else Theme.Motion.Toggle
		first = false
		value = on == true
		Interact.recolor(track, { BackgroundColor3 = if value then onToken else offToken }, duration)
		layout(duration)
	end

	Interact.watch(track, function(current, animate)
		state = current
		local duration = if animate then Interact.duration(current) else nil
		Animations.tween(track, {
			BackgroundTransparency = if current == "Disabled" then 0.55 elseif current == "Hover" then 0.12 else 0,
		}, duration)
		Animations.tween(knob, { BackgroundTransparency = if current == "Disabled" then 0.4 else 0 }, duration)
		if animate then
			layout(duration)
		end
	end)

	return track, render
end

function Toggle.new(ctx, parent, options)
	-- The whole row is the hit target; the switch itself is only 34x20.
	local self = setmetatable(Control.new(ctx, parent, options, false, true), Toggle)

	local track, render = Toggle.switch({ On = options.OnColor, Off = options.OffColor })
	track.Parent = self.widget
	self.track = track

	self:bind(options.Default == true, render)
	local function flip()
		if not self.disabled then
			self:SetValue(not self:GetValue())
		end
	end
	self.cleanup:connect(track.Activated, flip)
	self.cleanup:connect(self.Instance.Activated, flip)

	self:register("toggle switch")
	return self
end

function Toggle:normalize(value)
	return value == true
end

function Toggle:stateText()
	return if self:GetValue() then "On" else "Off"
end

return Toggle

end

-- Components/UpdateLog
loaders[nodes["Components/UpdateLog"]] = function(script, require)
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

end

-- Core/Animations
loaders[nodes["Core/Animations"]] = function(script, require)
local TweenService = game:GetService("TweenService")

local Animations = { reducedMotion = false }

local running = setmetatable({}, { __mode = "k" })

local function cancel(inst: Instance, goal: { [string]: any })
	local props = running[inst]
	if not props then
		return
	end
	for prop in goal do
		local tween = props[prop]
		if tween then
			tween:Cancel()
			props[prop] = nil
		end
	end
end

-- A newer tween on the same property always wins; no duration (or reduced motion) applies the goal at once.
function Animations.tween(
	inst: Instance,
	goal: { [string]: any },
	duration: number?,
	style: Enum.EasingStyle?,
	direction: Enum.EasingDirection?
): Tween?
	cancel(inst, goal)
	if Animations.reducedMotion or not duration or duration <= 0 then
		for prop, value in goal do
			inst[prop] = value
		end
		return nil
	end

	local tween = TweenService:Create(
		inst,
		TweenInfo.new(duration, style or Enum.EasingStyle.Quint, direction or Enum.EasingDirection.Out),
		goal
	)
	local props = running[inst] or {}
	running[inst] = props
	for prop in goal do
		props[prop] = tween
	end
	tween:Play()
	return tween
end

function Animations.spin(inst: GuiObject): () -> ()
	if Animations.reducedMotion then
		return function() end
	end
	inst.Rotation = 0
	local tween = TweenService:Create(inst, TweenInfo.new(0.9, Enum.EasingStyle.Linear, Enum.EasingDirection.In, -1), { Rotation = 360 })
	tween:Play()
	return function()
		tween:Cancel()
		inst.Rotation = 0
	end
end

-- Breathes between the current values and `goal` until the returned function is called, which restores the start.
function Animations.loop(inst: Instance, goal: { [string]: any }, period: number?): () -> ()
	if Animations.reducedMotion then
		return function() end
	end
	cancel(inst, goal)
	local start = {}
	for prop in goal do
		start[prop] = inst[prop]
	end
	local tween = TweenService:Create(
		inst,
		TweenInfo.new(period or 0.8, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true),
		goal
	)
	tween:Play()
	local stopped = false
	return function()
		if stopped then
			return
		end
		stopped = true
		tween:Cancel()
		for prop, value in start do
			inst[prop] = value
		end
	end
end

return Animations

end

-- Core/Blur
loaders[nodes["Core/Blur"]] = function(script, require)
local Lighting = game:GetService("Lighting")

local Animations = require(script.Parent.Animations)

-- One shared BlurEffect for every window; each owner asks for a size and the largest wins.
local NAME = "UILibraryBlur"

local Blur = {}

local owners = {}
local effect: BlurEffect?
local created = false
local originalSize = 0
local originalEnabled = false

local function target(): number
	local size = if originalEnabled then originalSize else 0
	for _, s in owners do
		size = math.max(size, s)
	end
	return size
end

local function ensure(): BlurEffect
	if effect and effect.Parent then
		return effect
	end
	local found = Lighting:FindFirstChild(NAME)
	if found and found:IsA("BlurEffect") then
		effect = found
		created = false
		originalSize, originalEnabled = found.Size, found.Enabled
	else
		effect = Instance.new("BlurEffect")
		effect.Name = NAME
		effect.Size = 0
		effect.Parent = Lighting
		created = true
		originalSize, originalEnabled = 0, false
	end
	return effect :: BlurEffect
end

function Blur.set(owner: any, size: number, duration: number?)
	assert(type(size) == "number" and size == size and math.abs(size) < math.huge, "BlurSize must be a finite number")
	local current = ensure()
	owners[owner] = math.clamp(size, 0, 56)
	current.Enabled = true
	Animations.tween(current, { Size = target() }, duration, Enum.EasingStyle.Quad)
end

function Blur.release(owner: any, duration: number?)
	if owners[owner] == nil and next(owners) ~= nil then
		return
	end
	owners[owner] = nil
	local current = effect
	if not current or not current.Parent then
		return
	end
	if next(owners) ~= nil then
		Animations.tween(current, { Size = target() }, duration, Enum.EasingStyle.Quad)
		return
	end
	local function done()
		if next(owners) == nil and effect == current then
			effect = nil
			if created then
				current:Destroy()
			else
				current.Size, current.Enabled = originalSize, originalEnabled
			end
		end
	end
	local tween = Animations.tween(current, { Size = if originalEnabled then originalSize else 0 }, duration, Enum.EasingStyle.Quad)
	if tween then
		tween.Completed:Once(function(state)
			if state == Enum.PlaybackState.Completed then
				done()
			end
		end)
	else
		done()
	end
end

function Blur.instanceCount(): number
	local count = 0
	for _, child in Lighting:GetChildren() do
		if child.Name == NAME then
			count += 1
		end
	end
	return count
end

return Blur

end

-- Core/Cleanup
loaders[nodes["Core/Cleanup"]] = function(script, require)
local Cleanup = {}
Cleanup.__index = Cleanup

export type Task = RBXScriptConnection | Instance | (() -> ()) | { Destroy: (any) -> () }

function Cleanup.new()
	return setmetatable({ tasks = {} }, Cleanup)
end

function Cleanup:add<T>(task: T): T
	table.insert(self.tasks, task)
	return task
end

function Cleanup:connect(signal: RBXScriptSignal, fn: (...any) -> ()): RBXScriptConnection
	return self:add(signal:Connect(fn))
end

function Cleanup:count(): number
	return #self.tasks
end

function Cleanup:clean()
	local tasks = self.tasks
	for i = #tasks, 1, -1 do
		local task = tasks[i]
		tasks[i] = nil
		local kind = typeof(task)
		if kind == "RBXScriptConnection" then
			task:Disconnect()
		elseif kind == "Instance" then
			task:Destroy()
		elseif kind == "function" then
			task()
		elseif kind == "table" and task.Destroy then
			task:Destroy()
		end
	end
end

Cleanup.Destroy = Cleanup.clean

return Cleanup

end

-- Core/Factory
loaders[nodes["Core/Factory"]] = function(script, require)
local Theme = require(script.Parent.Theme)

local Factory = {}

function Factory.new(className: string, props: { [string]: any }?, children: { Instance }?): any
	local inst = Instance.new(className)
	if inst:IsA("GuiObject") then
		inst.BorderSizePixel = 0
	end

	local parent
	for key, value in props or {} do
		if key == "Parent" then
			parent = value
		elseif key == "Theme" then
			Theme.bind(inst, value)
		else
			inst[key] = value
		end
	end

	for _, child in children or {} do
		child.Parent = inst
	end
	inst.Parent = parent
	return inst
end

function Factory.text(props: { [string]: any }, children: { Instance }?): any
	local typography = Theme.Typography[props.Typography or "Control"]
	assert(typography, `Unknown typography "{props.Typography}"`)
	local theme = { TextColor3 = "TextPrimary" }
	for key, value in props.Theme or {} do
		theme[key] = value
	end

	local merged = {
		BackgroundTransparency = 1,
		FontFace = typography.FontFace,
		TextSize = typography.TextSize,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Center,
		TextTruncate = Enum.TextTruncate.AtEnd,
		TextWrapped = false,
		TextTransparency = 0,
	}
	for key, value in props do
		if key ~= "ClassName" and key ~= "Typography" then
			merged[key] = value
		end
	end
	merged.Theme = theme
	merged.TextScaled = false
	merged.TextSize = math.max(1, math.round(merged.TextSize))

	return Factory.new(props.ClassName or "TextLabel", merged, children)
end

function Factory.button(props: { [string]: any }?, children: { Instance }?): TextButton
	local merged = { AutoButtonColor = false, Text = "", BackgroundTransparency = 1 }
	for key, value in props or {} do
		merged[key] = value
	end
	return Factory.new("TextButton", merged, children)
end

-- radius: pixels, or a corner-scale name ("XS" | "SM" | "MD" | "LG" | "XL" | "Card" | "Control" | "Window").
function Factory.corner(radius: number | string): UICorner
	if type(radius) == "string" then
		radius = Theme.get("Radius" .. radius)
	end
	return Factory.new("UICorner", { CornerRadius = UDim.new(0, radius) })
end

function Factory.round(): UICorner
	return Factory.new("UICorner", { CornerRadius = UDim.new(1, 0) })
end

function Factory.stroke(token: any?, transparency: number?): UIStroke
	return Factory.new("UIStroke", {
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
		Thickness = 1,
		Transparency = transparency or 0,
		Theme = { Color = token or "Border" },
	})
end

-- Glass edge: a hairline that catches light along the top and dims down the sides (theme token GlassRim, a
-- ColorSequence from top to bottom). Opaque on purpose: Roblox draws a stroke's rounded corners over the ends
-- of its straight edges, so a translucent stroke doubles up at every corner and the corners glow.
function Factory.rim(): UIStroke
	local stroke = Factory.new("UIStroke", {
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
		Thickness = 1,
		-- White, so the gradient's colours show as they are.
		Color = Color3.fromRGB(255, 255, 255),
	})
	Factory.new("UIGradient", { Rotation = 90, Parent = stroke, Theme = { Color = "GlassRim" } })
	return stroke
end

function Factory.padding(top: number, right: number?, bottom: number?, left: number?): UIPadding
	right = right or top
	return Factory.new("UIPadding", {
		PaddingTop = UDim.new(0, top),
		PaddingRight = UDim.new(0, right),
		PaddingBottom = UDim.new(0, bottom or top),
		PaddingLeft = UDim.new(0, left or right),
	})
end

function Factory.list(gap: number?, horizontal: boolean?, props: { [string]: any }?): UIListLayout
	local merged = {
		Padding = UDim.new(0, gap or 0),
		FillDirection = if horizontal then Enum.FillDirection.Horizontal else Enum.FillDirection.Vertical,
		SortOrder = Enum.SortOrder.LayoutOrder,
		VerticalAlignment = if horizontal then Enum.VerticalAlignment.Center else Enum.VerticalAlignment.Top,
	}
	for key, value in props or {} do
		merged[key] = value
	end
	return Factory.new("UIListLayout", merged)
end

function Factory.fill(): UIFlexItem
	return Factory.new("UIFlexItem", { FlexMode = Enum.UIFlexMode.Fill })
end

return Factory

end

-- Core/Icons
loaders[nodes["Core/Icons"]] = function(script, require)
local Theme = require(script.Parent.Theme)
local Factory = require(script.Parent.Factory)

-- Builder Icons ships with every Roblox client; icons render as font ligatures.
local FAMILY = "rbxasset://LuaPackages/Packages/_Index/BuilderIcons/BuilderIcons/BuilderIcons.json"

local Icons = {}

Icons.Font = {
	Regular = Font.new(FAMILY, Enum.FontWeight.Regular),
	Filled = Font.new(FAMILY, Enum.FontWeight.Bold),
}

Icons.Aliases = {
	settings = "gear",
	general = "gear",
	search = "magnifying-glass",
	home = "house",
	dashboard = "four-squares-grid",
	automation = "two-arrows-loop-clockwise",
	combat = "sword",
	movement = "person-running",
	visuals = "eye",
	misc = "three-dots-horizontal",
	back = "chevron-large-left",
	forward = "chevron-large-right",
	down = "chevron-small-down",
	right = "chevron-small-right",
	close = "x",
	add = "plus-small",
	remove = "minus",
	info = "circle-i",
	success = "circle-check",
	warning = "triangle-exclamation",
	error = "circle-x",
	reset = "arrow-rotate-right",
	delete = "trash-can",
	edit = "pencil",
	color = "paint-brush",
	keybind = "keyboard",
	sidebar = "sidebar",
	maximize = "dual-arrows-to-corners",
	minimize = "minus",
	check = "check-small",
	clear = "circle-x",
	workspace = "three-stacked-squares-tilted",
	-- Builder Icons has no bare "play"; without this the glyph renders empty.
	play = "play-large",
}

function Icons.name(icon: string): string
	local alias = Icons.Aliases[string.lower(icon)]
	if alias then
		return alias
	end
	if string.find(icon, "%u") then
		local kebab = string.gsub(icon, "(%l)(%u)", "%1-%2")
		kebab = string.gsub(kebab, "(%d)(%u)", "%1-%2")
		kebab = string.gsub(kebab, "_", "-")
		return string.lower(kebab)
	end
	return icon
end

function Icons.spec(icon: any): { [string]: any }
	if type(icon) == "table" then
		return icon
	end
	return { Icon = icon or "circle", Color = "TextSecondary" }
end

-- Sets an icon's tint whether it rendered as a font glyph or an image.
function Icons.tint(inst: GuiObject, token: any)
	if inst:IsA("TextLabel") then
		Theme.bind(inst, { TextColor3 = token })
	elseif inst:IsA("ImageLabel") then
		Theme.bind(inst, { ImageColor3 = token })
	end
end

function Icons.isImage(icon: any): boolean
	return type(icon) == "string" and (string.find(icon, "^rbxasset") ~= nil or string.find(icon, "^rbxthumb") ~= nil or string.find(icon, "^http") ~= nil)
end

-- spec: "gear" | "rbxassetid://..." | { Icon = "gear", Color = Color3|token, Tile = Color3|token, Filled = bool }
function Icons.create(spec: any, size: number, props: { [string]: any }?): GuiObject
	local options = if type(spec) == "table" then spec else { Icon = spec }
	local icon = options.Icon or options.Image
	local color = options.Color or "TextSecondary"

	local inst
	if Icons.isImage(icon) then
		inst = Factory.new("ImageLabel", {
			Size = UDim2.fromOffset(size, size),
			BackgroundTransparency = 1,
			Image = icon,
			ScaleType = Enum.ScaleType.Fit,
			Theme = if options.Tint then { ImageColor3 = color } else nil,
		})
	else
		inst = Factory.new("TextLabel", {
			Size = UDim2.fromOffset(size, size),
			BackgroundTransparency = 1,
			FontFace = if options.Filled then Icons.Font.Filled else Icons.Font.Regular,
			Text = Icons.name(icon or "circle"),
			TextSize = size,
			TextScaled = false,
			TextXAlignment = Enum.TextXAlignment.Center,
			TextYAlignment = Enum.TextYAlignment.Center,
			Theme = { TextColor3 = color },
		})
	end

	if options.Tile then
		local tile = Factory.new("Frame", {
			Size = UDim2.fromOffset(size + 8, size + 8),
			Theme = { BackgroundColor3 = options.Tile },
		}, { Factory.corner(math.round((size + 8) * 0.26)) })
		inst.AnchorPoint = Vector2.new(0.5, 0.5)
		inst.Position = UDim2.fromScale(0.5, 0.5)
		if not options.Color then
			Theme.bind(inst, { [if inst:IsA("TextLabel") then "TextColor3" else "ImageColor3"] = Color3.new(1, 1, 1) })
		end
		inst.Parent = tile
		inst = tile
	end

	for key, value in props or {} do
		if key == "Parent" then
			continue
		end
		inst[key] = value
	end
	if props and props.Parent then
		inst.Parent = props.Parent
	end
	return inst
end

return Icons

end

-- Core/Input
loaders[nodes["Core/Input"]] = function(script, require)
local UserInputService = game:GetService("UserInputService")

local Input = {}

local NAMES = {
	LeftShift = "Left Shift",
	RightShift = "Right Shift",
	LeftControl = "Left Ctrl",
	RightControl = "Right Ctrl",
	LeftAlt = "Left Alt",
	RightAlt = "Right Alt",
	Return = "Enter",
	Backspace = "Backspace",
	Space = "Space",
	Escape = "Esc",
	Comma = ",",
	Period = ".",
	Slash = "/",
	Semicolon = ";",
	Quote = "'",
	LeftBracket = "[",
	RightBracket = "]",
	BackSlash = "\\",
	Minus = "-",
	Equals = "=",
	Backquote = "`",
	Up = "↑",
	Down = "↓",
	Left = "←",
	Right = "→",
	MouseButton1 = "Mouse 1",
	MouseButton2 = "Mouse 2",
	MouseButton3 = "Mouse 3",
}

for i = 0, 9 do
	local names = { "Zero", "One", "Two", "Three", "Four", "Five", "Six", "Seven", "Eight", "Nine" }
	NAMES[names[i + 1]] = tostring(i)
end

function Input.keyName(key: EnumItem?): string
	if not key then
		return "None"
	end
	return NAMES[key.Name] or key.Name
end

function Input.ctrlDown(): boolean
	return UserInputService:IsKeyDown(Enum.KeyCode.LeftControl)
		or UserInputService:IsKeyDown(Enum.KeyCode.RightControl)
		or UserInputService:IsKeyDown(Enum.KeyCode.LeftSuper)
		or UserInputService:IsKeyDown(Enum.KeyCode.RightSuper)
end

function Input.isPointer(input: InputObject): boolean
	return input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch
end

function Input.isMove(input: InputObject): boolean
	return input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch
end

-- InputObject.Position and AbsolutePosition already use screen pixels; do not add the inset twice.
function Input.position(input: InputObject): Vector2
	return Vector2.new(input.Position.X, input.Position.Y)
end

function Input.inside(gui: GuiObject, point: Vector2): boolean
	local pos, size = gui.AbsolutePosition, gui.AbsoluteSize
	return point.X >= pos.X and point.X <= pos.X + size.X and point.Y >= pos.Y and point.Y <= pos.Y + size.Y
end

-- Calls onMove(position) until the pointer is released. Returns a stop function.
function Input.drag(start: InputObject, onMove: (Vector2) -> (), onEnd: (() -> ())?): () -> ()
	local moved, ended, unfocused
	local function stop()
		if moved then
			moved:Disconnect()
			ended:Disconnect()
			unfocused:Disconnect()
			moved = nil
			if onEnd then
				onEnd()
			end
		end
	end

	moved = UserInputService.InputChanged:Connect(function(input)
		if (start.UserInputType == Enum.UserInputType.Touch and input == start)
			or (start.UserInputType == Enum.UserInputType.MouseButton1 and input.UserInputType == Enum.UserInputType.MouseMovement) then
			if input.UserInputState == Enum.UserInputState.Cancel then stop() return end
			onMove(Input.position(input))
		end
	end)
	ended = UserInputService.InputEnded:Connect(function(input)
		if input == start or (start.UserInputType ~= Enum.UserInputType.Touch and input.UserInputType == Enum.UserInputType.MouseButton1) then
			stop()
		end
	end)
	unfocused = UserInputService.WindowFocusReleased:Connect(stop)
	onMove(Input.position(start))
	return stop
end

-- One shared InputBegan connection; handlers run newest-first and may return true to consume.
local handlers = {}
local connection

function Input.listen(fn: (InputObject, boolean) -> boolean?): () -> ()
	table.insert(handlers, fn)
	if not connection then
		connection = UserInputService.InputBegan:Connect(function(input, processed)
			for i = #handlers, 1, -1 do
				local handler = handlers[i]
				if handler and handler(input, processed) then
					return
				end
			end
		end)
	end
	return function()
		local index = table.find(handlers, fn)
		if index then
			table.remove(handlers, index)
		end
		if #handlers == 0 and connection then
			connection:Disconnect()
			connection = nil
		end
	end
end

function Input.handlerCount(): number
	return #handlers
end

return Input

end

-- Core/Interact
loaders[nodes["Core/Interact"]] = function(script, require)
local Theme = require(script.Parent.Theme)
local Factory = require(script.Parent.Factory)
local Animations = require(script.Parent.Animations)

-- One vocabulary for pointer feedback: every interactive surface is Idle, Hover, Press or Disabled.
-- GuiState covers mouse and touch alike, so controls never wire MouseEnter/MouseLeave by hand.
local Interact = {}

export type State = "Idle" | "Hover" | "Press" | "Disabled"
export type Look = { any } -- { colorToken, backgroundTransparency? }

-- Instances whose look is driven by a painter. Generic "dim when disabled" passes leave these alone.
Interact.painted = setmetatable({}, { __mode = "k" })

function Interact.own(inst: Instance)
	Interact.painted[inst] = true
end

function Interact.state(button: GuiObject): State
	if button.Interactable == false then
		return "Disabled"
	end
	local state = button.GuiState
	if state == Enum.GuiState.Press then
		return "Press"
	elseif state == Enum.GuiState.Hover then
		return "Hover"
	elseif state == Enum.GuiState.NonInteractable then
		return "Disabled"
	end
	return "Idle"
end

function Interact.duration(state: State): number?
	return if state == "Press" then Theme.Motion.Press else Theme.Motion.Hover
end

-- Rebinds theme tokens and eases from the colour on screen to the new one, so theme switches stay correct.
function Interact.recolor(inst: Instance, map: { [string]: any }, duration: number?)
	local from = {}
	for prop in map do
		from[prop] = inst[prop]
	end
	Theme.bind(inst, map)
	local goal = {}
	for prop in map do
		goal[prop] = inst[prop]
	end
	if duration and duration > 0 and not Animations.reducedMotion then
		for prop in map do
			inst[prop] = from[prop]
		end
	end
	-- Always routed through tween so an older colour tween on the same property is cancelled.
	Animations.tween(inst, goal, duration)
end

-- paint(state, animate) runs now and on every state change. Returns a disconnect function.
function Interact.watch(button: GuiObject, paint: (State, boolean) -> (), cleanup: any?): () -> ()
	Interact.painted[button] = true
	local function update()
		paint(Interact.state(button), true)
	end
	local stateChanged = button:GetPropertyChangedSignal("GuiState"):Connect(update)
	local interactableChanged = button:GetPropertyChangedSignal("Interactable"):Connect(update)
	paint(Interact.state(button), false)
	local function stop()
		stateChanged:Disconnect()
		interactableChanged:Disconnect()
	end
	if cleanup then
		cleanup:add(stop)
	end
	return stop
end

-- looks: { Idle = { "Token", alpha }, Hover = ..., Press = ..., Disabled = ... }; missing states fall back to Idle.
-- `target` paints another instance than the one being watched (a row painting its highlight, say).
function Interact.fill(button: GuiObject, looks: { [string]: Look }, cleanup: any?, target: GuiObject?): () -> ()
	local surface = target or button
	Interact.painted[surface] = true
	return Interact.watch(button, function(state, animate)
		local look = looks[state] or looks.Idle
		local duration = if animate then Interact.duration(state) else nil
		Interact.recolor(surface, { BackgroundColor3 = look[1] }, duration)
		Animations.tween(surface, { BackgroundTransparency = look[2] or 0 }, duration)
	end, cleanup)
end

-- Dips the button while it is held. The UIScale is returned so callers can parent or reuse it.
function Interact.press(button: GuiObject, amount: number?, cleanup: any?): UIScale
	local scale = Factory.new("UIScale", { Parent = button })
	Interact.watch(button, function(state, animate)
		Animations.tween(
			scale,
			{ Scale = if state == "Press" then amount or 0.97 else 1 },
			if animate then Interact.duration(state) else nil,
			Enum.EasingStyle.Quad
		)
	end, cleanup)
	return scale
end

-- Standard looks, so every filled control and every quiet row reacts the same way.
Interact.Looks = {
	Control = {
		Idle = { "SurfaceActive", 0 },
		Hover = { "ControlHover", 0 },
		Press = { "ControlPress", 0 },
		Disabled = { "SurfaceActive", 0.55 },
	},
	Quiet = {
		Idle = { "SurfaceHover", 1 },
		Hover = { "SurfaceHover", 0 },
		Press = { "SurfaceActive", 0 },
		Disabled = { "SurfaceHover", 1 },
	},
	Row = {
		Idle = { "SurfaceHover", 1 },
		Hover = { "SurfaceHover", 0.45 },
		Press = { "SurfaceHover", 0.1 },
		Disabled = { "SurfaceHover", 1 },
	},
	Accent = {
		Idle = { "Accent", 0 },
		Hover = { "AccentHover", 0 },
		Press = { "AccentPress", 0 },
		Disabled = { "Accent", 0.6 },
	},
	Danger = {
		Idle = { "Danger", 0 },
		Hover = { "DangerHover", 0 },
		Press = { "DangerPress", 0 },
		Disabled = { "Danger", 0.6 },
	},
}

return Interact

end

-- Core/Registry
loaders[nodes["Core/Registry"]] = function(script, require)
local Registry = {}
Registry.__index = Registry

export type Entry = {
	id: string,
	kind: "page" | "card" | "control",
	title: string,
	subtitle: string?,
	keywords: string?,
	aliases: (string | { string })?,
	icon: any?,
	state: (() -> string?)?,
	shortcut: string?,
	activate: () -> (),
	visible: (() -> boolean)?,
}

function Registry.new()
	return setmetatable({ entries = {}, order = {}, counter = 0 }, Registry)
end

function Registry:add(entry: Entry): () -> ()
	assert(type(entry.id) == "string" and entry.id ~= "" and type(entry.title) == "string" and type(entry.activate) == "function", "Search entries need an id, title and activate callback")
	self:remove(entry.id)
	self.counter += 1
	local record = {
		entry = entry,
		index = self.counter,
		title = string.lower(entry.title),
		haystack = "",
	}
	self.entries[entry.id] = record
	table.insert(self.order, record)
	self:update(entry.id, {})
	return function()
		if self.entries[entry.id] == record then
			self:remove(entry.id)
		end
	end
end

function Registry:remove(id: string)
	local record = self.entries[id]
	if record then
		self.entries[id] = nil
		local index = table.find(self.order, record)
		if index then
			table.remove(self.order, index)
		end
	end
end

function Registry:update(id: string, fields: { [string]: any })
	local record = self.entries[id]
	if not record then
		return
	end
	for key, value in fields do
		record.entry[key] = value
	end
	local entry = record.entry
	record.title = string.lower(entry.title)
	local aliases = if type(entry.aliases) == "table" then table.concat(entry.aliases, " ") else entry.aliases or ""
	record.haystack = string.lower(`{entry.title} {entry.subtitle or ""} {entry.keywords or ""} {aliases}`)
end

function Registry:get(id: string): Entry?
	local record = self.entries[id]
	return record and record.entry
end

function Registry:count(): number
	return #self.order
end

local KIND_BONUS = { page = 30, card = 20, control = 0 }

local function score(record, terms: { string }): number?
	local total = KIND_BONUS[record.entry.kind] or 0
	local phrase = table.concat(terms, " ")
	if record.title == phrase then
		total += 1000
	elseif string.sub(record.title, 1, #phrase) == phrase then
		total += 500
	end
	for i, term in terms do
		local at = string.find(record.haystack, term, 1, true)
		if not at then
			return nil
		end
		if i == 1 and string.sub(record.title, 1, #term) == term then
			total += 100
		elseif string.find(record.title, " " .. term, 1, true) then
			total += 60
		elseif string.find(record.title, term, 1, true) then
			total += 40
		else
			total += 10
		end
	end
	return total - #record.title * 0.1
end

function Registry:search(query: string, limit: number?): { Entry }
	local terms = string.split(string.lower(query), " ")
	for i = #terms, 1, -1 do
		if terms[i] == "" then
			table.remove(terms, i)
		end
	end

	local hits = {}
	for _, record in self.order do
		local visible = record.entry.visible
		if visible and not visible() then
			continue
		end
		local value = if #terms == 0 then 0 else score(record, terms)
		if value then
			table.insert(hits, { record = record, score = value })
		end
	end

	table.sort(hits, function(a, b)
		if a.score ~= b.score then
			return a.score > b.score
		end
		return a.record.index < b.record.index
	end)

	local out = {}
	for i = 1, math.min(#hits, limit or 50) do
		out[i] = hits[i].record.entry
	end
	return out
end

return Registry

end

-- Core/Shadow
loaders[nodes["Core/Shadow"]] = function(script, require)
local Theme = require(script.Parent.Theme)
local Factory = require(script.Parent.Factory)
local Animations = require(script.Parent.Animations)

-- Soft drop shadow built from stacked translucent frames, so it needs no image asset.
-- The layers live in a host that covers exactly the surface they belong to; the surface draws over
-- their centre, leaving a halo that is densest at the edge and falls off towards `Spread`.
local Shadow = {}
Shadow.__index = Shadow

export type Options = {
	Radius: number?, -- corner radius of the surface casting the shadow
	Spread: number?, -- how far the halo reaches, in pixels
	Layers: number?,
	OffsetY: number?, -- pushes the shadow down so the surface reads as lifted
	Strength: number?, -- multiplier on the theme's ShadowAlpha
	-- Halo only outside the surface's edge, for glass: a filled shadow would show through it and dull it.
	-- An outline halo cannot be offset without a gap at the lifted edge, so OffsetY is ignored.
	Outline: boolean?,
}

Shadow.Presets = {
	Small = { Spread = 10, Layers = 4, OffsetY = 3, Strength = 0.75 },
	Medium = { Spread = 22, Layers = 6, OffsetY = 7, Strength = 1 },
	Large = { Spread = 34, Layers = 7, OffsetY = 12, Strength = 1.1 },
}

-- host: a frame laid over the surface's bounds. It must not clip its descendants.
function Shadow.new(host: GuiObject, options: Options?)
	local config = options or {}
	local spread = config.Spread or 22
	local count = math.max(1, config.Layers or 6)
	local radius = config.Radius or 12
	-- All layers overlap at the surface edge, where their opacities compound to the peak. Layer i (outermost
	-- first) carries a share of it: filled layers share it equally; outline layers carry more the closer they
	-- sit to the edge, so the halo fades to nothing in steps too small to read as rings.
	local total = count * (count + 1) / 2
	local function layerOpacities(): { number }
		local peak = math.clamp((Theme.get("ShadowAlpha") or 0.4) * (config.Strength or 1), 0, 0.9)
		local out = {}
		for i = 1, count do
			out[i] = 1 - (1 - peak) ^ (if config.Outline then i / total else 1 / count)
		end
		return out
	end
	local opacities = layerOpacities()

	-- paints[i] is the instance and property that carry layer i's opacity.
	local self = setmetatable({ layers = {}, paints = {}, opacities = opacities, visible = true }, Shadow)
	-- Light and dark themes cast shadows of different weight.
	self.unsubscribe = Theme.onChanged(function()
		self.opacities = layerOpacities()
		if self.visible then
			self:setVisible(true)
		end
	end)
	for i = 1, count do
		local opacity = opacities[i]
		if config.Outline then
			-- Evenly spaced bands, one per layer; the weighting above shapes the falloff.
			local reach = spread * (count - i + 1) / count
			-- Strokes sit outside the layer's border, so the surface's own area stays clear.
			local stroke = Factory.new("UIStroke", {
				ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
				Thickness = math.max(1, math.round(reach)),
				Transparency = 1 - opacity,
				Theme = { Color = "Shadow" },
			})
			self.layers[i] = Factory.new("Frame", {
				Name = "ShadowLayer",
				Size = UDim2.fromScale(1, 1),
				BackgroundTransparency = 1,
				Interactable = false,
				Parent = host,
			}, { Factory.corner(radius), stroke })
			self.paints[i] = { stroke, "Transparency" }
		else
			-- Squaring the step packs the layers near the edge, which gives a natural, fast falloff.
			local reach = spread * ((count - i + 1) / count) ^ 2
			local grow = math.round(reach * 2)
			self.layers[i] = Factory.new("Frame", {
				Name = "ShadowLayer",
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.new(0.5, 0, 0.5, config.OffsetY or math.round(spread * 0.3)),
				Size = UDim2.new(1, grow, 1, grow),
				BackgroundTransparency = 1 - opacity,
				Interactable = false,
				Parent = host,
				Theme = { BackgroundColor3 = "Shadow" },
			}, { Factory.corner(radius + math.round(reach)) })
			self.paints[i] = { self.layers[i], "BackgroundTransparency" }
		end
	end
	return self
end

-- Fades the whole shadow in or out. Returns the tween of the last layer, if one is running.
function Shadow:setVisible(visible: boolean, duration: number?): Tween?
	self.visible = visible
	local tween
	for i, paint in self.paints do
		tween = Animations.tween(paint[1], { [paint[2]] = if visible then 1 - self.opacities[i] else 1 }, duration, Enum.EasingStyle.Quad)
	end
	return tween
end

function Shadow:Destroy()
	if self.unsubscribe then
		self.unsubscribe()
		self.unsubscribe = nil
	end
	for _, layer in self.layers do
		layer:Destroy()
	end
	table.clear(self.layers)
	table.clear(self.paints)
end

return Shadow

end

-- Core/Store
loaders[nodes["Core/Store"]] = function(script, require)
local Store = {}
Store.__index = Store

export type Adapter = {
	Load: (() -> { [string]: any }?)?,
	Save: (({ [string]: any }) -> ())?,
	Delay: number?,
}

local function encode(value: any): any
	local kind = typeof(value)
	if kind == "Color3" then
		return { __color = value:ToHex() }
	elseif kind == "EnumItem" then
		return { __enum = tostring(value.EnumType), name = value.Name }
	elseif kind == "table" then
		local out = {}
		for key, item in value do
			out[key] = encode(item)
		end
		return out
	end
	return value
end

local function decode(value: any): any
	if type(value) ~= "table" then
		return value
	end
	if value.__color then
		local ok, color = pcall(Color3.fromHex, value.__color)
		return if ok then color else nil
	end
	if value.__enum then
		local ok, item = pcall(function()
			return Enum[value.__enum][value.name]
		end)
		return if ok then item else nil
	end
	local out = {}
	for key, item in value do
		out[key] = decode(item)
	end
	return out
end

Store.encode = encode
Store.decode = decode

function Store.new(adapter: Adapter?)
	local self = setmetatable({ values = {}, listeners = {}, saved = {}, defined = {}, normalizers = {}, adapter = adapter, auto = 0 }, Store)
	if adapter and adapter.Load then
		local ok, data = pcall(adapter.Load)
		if ok and type(data) == "table" then
			self.saved = data
		elseif not ok then
			warn(`[MacUI] settings failed to load: {data}`)
		end
	end
	return self
end

function Store:define(id: string?, default: any, normalize: ((any) -> any)?): (string, any)
	if id == nil then
		repeat self.auto += 1; id = `_auto{self.auto}` until not self.defined[id]
	end
	assert(type(id) == "string" and id ~= "", "Flag Id must be a non-empty string")
	assert(not self.defined[id], `Flag id "{id}" already exists in this window`)

	local value = default
	local raw = self.saved[id]
	if raw ~= nil then
		local decoded = decode(raw)
		if decoded ~= nil and typeof(decoded) == typeof(default) then
			value = decoded
		end
	end
	if normalize then value = normalize(value) end
	self.defined[id] = true
	self.normalizers[id] = normalize
	self.values[id] = value
	return id, value
end

function Store:get(id: string): any
	return self.values[id]
end

function Store:set(id: string, value: any): boolean
	if self.normalizers[id] then value = self.normalizers[id](value) end
	local old = self.values[id]
	if old == value and type(value) ~= "table" then
		return false
	end
	self.values[id] = value
	local list = self.listeners[id]
	if list then
		for _, fn in table.clone(list) do
			fn(value, old)
		end
	end
	self:_queueSave()
	return true
end

function Store:observe(id: string, fn: (any, any) -> ()): () -> ()
	local list = self.listeners[id]
	if not list then
		list = {}
		self.listeners[id] = list
	end
	table.insert(list, fn)
	return function()
		local index = table.find(list, fn)
		if index then
			table.remove(list, index)
		end
	end
end

-- Drops the value only; other subscribers (e.g. Window:OnFlagChanged) keep their listeners.
function Store:remove(id: string)
	self.values[id] = nil
	self.defined[id] = nil
	self.normalizers[id] = nil
end

function Store:snapshot(): { [string]: any }
	local out = {}
	for id, value in self.values do
		if string.sub(id, 1, 1) ~= "_" then
			out[id] = encode(value)
		end
	end
	return out
end

function Store:_queueSave()
	local adapter = self.adapter
	if not (adapter and adapter.Save) or self.pending then
		return
	end
	self.pending = true
	task.delay(adapter.Delay or 2, function()
		self.pending = false
		local ok, err = pcall(adapter.Save, self:snapshot())
		if not ok then
			warn(`[MacUI] settings failed to save: {err}`)
		end
	end)
end

return Store

end

-- Core/Theme
loaders[nodes["Core/Theme"]] = function(script, require)
local FAMILY = "rbxasset://fonts/families/Roboto.json"

local Theme = {}

Theme.Fonts = {
	Regular = Font.new(FAMILY, Enum.FontWeight.Regular),
	Medium = Font.new(FAMILY, Enum.FontWeight.Medium),
	-- ponytail: bundled Roboto resolves 600 to a nearby face; upload a family for exact SemiBold.
	SemiBold = Font.new(FAMILY, Enum.FontWeight.SemiBold),
}

Theme.TextSize = { Body = 13, Small = 12, Title = 18, Section = 13 }

Theme.Typography = {
	WindowTitle = { FontFace = Theme.Fonts.SemiBold, TextSize = 18 },
	Navigation = { FontFace = Theme.Fonts.Medium, TextSize = 14 },
	Feature = { FontFace = Theme.Fonts.Medium, TextSize = 14 },
	Section = { FontFace = Theme.Fonts.Medium, TextSize = 13 },
	-- Group captions sit above their rows, so they are smaller and quieter than a row title.
	SectionHeader = { FontFace = Theme.Fonts.SemiBold, TextSize = 12 },
	Control = { FontFace = Theme.Fonts.Regular, TextSize = 13 },
	Description = { FontFace = Theme.Fonts.Regular, TextSize = 12 },
	Hint = { FontFace = Theme.Fonts.Medium, TextSize = 11 },
	-- Status pills and counts: tinted text at 11px Medium renders thin and soft, so badges sit a step heavier.
	Badge = { FontFace = Theme.Fonts.SemiBold, TextSize = 12 },
	-- Captions above a field (compact dropdown grids); 12px keeps them crisp where 11px blurred.
	Label = { FontFace = Theme.Fonts.Medium, TextSize = 12 },
	Search = { FontFace = Theme.Fonts.Regular, TextSize = 14 },
}

Theme.Motion = {
	Hover = 0.12,
	Select = 0.15,
	Page = 0.22,
	Toggle = 0.18,
	Expand = 0.2,
	Dropdown = 0.15,
	Popup = 0.18,
	Notify = 0.22,
	Minimize = 0.25,
	Press = 0.09,
	Fade = 0.14,
	Reorder = 0.24,
}

-- Glass: BackgroundTransparency of each frosted layer while a window is Acrylic. Window and Sidebar are
-- relative to the window's BackgroundTransparency at its default; panes sit on the window; overlays float
-- over content that the blur cannot reach, so they stay nearly solid to keep text behind them out of the way.
Theme.Glass = {
	Window = 0.2,
	Sidebar = 0.42,
	Pane = 0.36,
	Tile = 0.3,
	Selection = 0.3,
	Overlay = 0.06,
	-- The narrow layout slides the sidebar over the page, where see-through glass would show page text.
	Drawer = 0.04,
	Sheen = 0.93,
}

local Dark = {
	Background = Color3.fromRGB(16, 16, 18),
	Sidebar = Color3.fromRGB(29, 29, 31),
	Surface = Color3.fromRGB(25, 25, 27),
	SurfaceHover = Color3.fromRGB(39, 39, 41),
	SurfaceActive = Color3.fromRGB(51, 51, 53),
	Border = Color3.fromRGB(60, 60, 64),
	Shadow = Color3.fromRGB(0, 0, 0),
	Sheen = Color3.fromRGB(255, 255, 255),
	-- Light-catching edge of glass surfaces, top to bottom (see Factory.rim). Solid colours: a translucent
	-- stroke shows bright spots at its rounded corners.
	GlassRim = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(116, 116, 122)),
		ColorSequenceKeypoint.new(0.45, Color3.fromRGB(56, 56, 61)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(70, 70, 75)),
	}),

	-- Filled controls rest on SurfaceActive and get lighter as the pointer engages them.
	ControlHover = Color3.fromRGB(62, 62, 66),
	ControlPress = Color3.fromRGB(74, 74, 79),
	SwitchOff = Color3.fromRGB(58, 58, 62),

	TextPrimary = Color3.fromRGB(245, 245, 247),
	TextSecondary = Color3.fromRGB(178, 178, 184),
	TextMuted = Color3.fromRGB(143, 143, 151),
	TextDisabled = Color3.fromRGB(111, 111, 119),

	Accent = Color3.fromRGB(110, 168, 255),
	AccentHover = Color3.fromRGB(136, 185, 255),
	AccentPress = Color3.fromRGB(90, 146, 232),
	Success = Color3.fromRGB(48, 209, 88),
	Warning = Color3.fromRGB(255, 159, 10),
	Danger = Color3.fromRGB(255, 69, 58),
	DangerHover = Color3.fromRGB(255, 98, 88),
	DangerPress = Color3.fromRGB(222, 56, 46),
	UpdateAdded = Color3.fromRGB(96, 202, 139),
	UpdateFixed = Color3.fromRGB(239, 164, 94),
	UpdateRemoved = Color3.fromRGB(240, 120, 121),
	UpdateText = Color3.fromRGB(219, 219, 224),
	-- Item rarity, as games conventionally colour it (Auto Play unit lists and thumbnails).
	RarityCommon = Color3.fromRGB(160, 160, 168),
	RarityUncommon = Color3.fromRGB(96, 202, 139),
	RarityRare = Color3.fromRGB(96, 160, 255),
	RarityEpic = Color3.fromRGB(176, 124, 255),
	RarityLegendary = Color3.fromRGB(255, 184, 64),
	RarityMythic = Color3.fromRGB(255, 92, 128),
	RaritySecret = Color3.fromRGB(90, 226, 216),

	Palette = Color3.fromRGB(27, 27, 29),
	PaletteBorder = Color3.fromRGB(69, 69, 72),
	PaletteSelected = Color3.fromRGB(50, 50, 53),
	PaletteDivider = Color3.fromRGB(54, 54, 56),
	PalettePlaceholder = Color3.fromRGB(146, 146, 151),
	Knob = Color3.fromRGB(255, 255, 255),
	-- Text on an Accent fill. The dark theme's accent is a light blue that white text reads poorly on (about
	-- 2.4:1), so it carries deep navy instead (about 7:1). Danger fills stay saturated and keep white text.
	OnAccent = Color3.fromRGB(6, 28, 66),
	OnDanger = Color3.fromRGB(255, 255, 255),
	Scrim = Color3.fromRGB(0, 0, 0),

	RadiusWindow = 22,
	RadiusCard = 12,
	RadiusControl = 9,
	-- Corner scale: XS chips and markers, SM menu rows and badges, MD controls, LG panels, XL dialogs.
	RadiusXS = 4,
	RadiusSM = 6,
	RadiusMD = 8,
	RadiusLG = 12,
	RadiusXL = 16,

	SpacingSmall = 6,
	SpacingMedium = 12,
	SpacingLarge = 18,

	ControlHeight = 28,
	-- Peak opacity of a floating surface's drop shadow.
	ShadowAlpha = 0.46,
}

local Light = setmetatable({
	Background = Color3.fromRGB(246, 246, 247),
	Sidebar = Color3.fromRGB(236, 236, 238),
	Surface = Color3.fromRGB(255, 255, 255),
	SurfaceHover = Color3.fromRGB(240, 240, 242),
	SurfaceActive = Color3.fromRGB(226, 226, 229),
	Border = Color3.fromRGB(212, 212, 216),
	-- White along the top, settling to the light border grey down the sides.
	GlassRim = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 255, 255)),
		ColorSequenceKeypoint.new(0.45, Color3.fromRGB(214, 214, 220)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(226, 226, 231)),
	}),

	ControlHover = Color3.fromRGB(216, 216, 220),
	ControlPress = Color3.fromRGB(203, 203, 208),
	SwitchOff = Color3.fromRGB(198, 198, 204),

	-- Muted text stays readable on white (about 5:1); disabled text is deliberately fainter than it.
	TextPrimary = Color3.fromRGB(28, 28, 30),
	TextSecondary = Color3.fromRGB(99, 99, 104),
	TextMuted = Color3.fromRGB(110, 110, 116),
	TextDisabled = Color3.fromRGB(174, 174, 180),

	Accent = Color3.fromRGB(0, 122, 255),
	AccentHover = Color3.fromRGB(36, 142, 255),
	AccentPress = Color3.fromRGB(0, 104, 222),
	Success = Color3.fromRGB(40, 167, 69),
	Warning = Color3.fromRGB(230, 140, 0),
	Danger = Color3.fromRGB(230, 57, 47),
	DangerHover = Color3.fromRGB(240, 82, 72),
	DangerPress = Color3.fromRGB(204, 44, 35),
	UpdateAdded = Color3.fromRGB(28, 121, 72),
	UpdateFixed = Color3.fromRGB(155, 79, 24),
	UpdateRemoved = Color3.fromRGB(183, 45, 45),
	UpdateText = Color3.fromRGB(28, 28, 30),
	-- Darker rarity shades keep the labels readable on white.
	RarityCommon = Color3.fromRGB(110, 110, 118),
	RarityUncommon = Color3.fromRGB(28, 140, 72),
	RarityRare = Color3.fromRGB(0, 104, 220),
	RarityEpic = Color3.fromRGB(124, 60, 214),
	RarityLegendary = Color3.fromRGB(176, 112, 0),
	RarityMythic = Color3.fromRGB(206, 36, 76),
	RaritySecret = Color3.fromRGB(0, 138, 132),

	Palette = Color3.fromRGB(252, 252, 253),
	PaletteBorder = Color3.fromRGB(208, 208, 212),
	PaletteSelected = Color3.fromRGB(230, 230, 233),
	PaletteDivider = Color3.fromRGB(212, 212, 216),
	PalettePlaceholder = Color3.fromRGB(115, 115, 122),
	-- The light theme's accent is a saturated blue, where white text reads best.
	OnAccent = Color3.fromRGB(255, 255, 255),

	ShadowAlpha = 0.24,
}, { __index = Dark })

Theme.Presets = { Dark = Dark, Light = Light }
Theme.name = "Dark"

local current = Dark
-- Session-wide tokens laid over whichever preset is active (Theme.setAccent); they survive theme switches.
local overrides = {}
local bindings = {}
local listeners = {}
local disabledText = setmetatable({}, { __mode = "k" })

local function lookup(token)
	local value = overrides[token]
	if value ~= nil then
		return value
	end
	return current[token]
end

local function resolve(token)
	if type(token) == "function" then
		token = token()
	end
	if typeof(token) == "Color3" then
		return token
	end
	return lookup(token)
end

local function apply(inst, prop, token)
	inst[prop] = if prop == "TextColor3" and disabledText[inst] then lookup("TextDisabled") else resolve(token)
end

-- Re-applies every binding and tells listeners, after the preset or an override changes.
local function refresh()
	for inst, map in bindings do
		for prop, token in map do
			apply(inst, prop, token)
		end
	end
	for _, fn in table.clone(listeners) do
		fn()
	end
end

function Theme.get(token: string): any
	return lookup(token)
end

-- map: { Property = "Token" | () -> "Token" | Color3 }
function Theme.bind(inst: Instance, map: { [string]: any })
	local existing = bindings[inst]
	if not existing then
		existing = {}
		bindings[inst] = existing
		inst.Destroying:Once(function()
			bindings[inst] = nil
		end)
	end
	for prop, token in map do
		existing[prop] = token
		apply(inst, prop, token)
	end
end

-- Keep the original color binding so enabling restores semantic/custom colors.
function Theme.setTextDisabled(inst: TextLabel | TextButton | TextBox, disabled: boolean)
	if not bindings[inst] or bindings[inst].TextColor3 == nil then
		Theme.bind(inst, { TextColor3 = inst.TextColor3 })
	end
	disabledText[inst] = disabled or nil
	inst.TextTransparency = 0
	apply(inst, "TextColor3", bindings[inst].TextColor3)
end

function Theme.resolve(inst: Instance, prop: string): any
	local map = bindings[inst]
	return map and map[prop] and resolve(map[prop])
end

function Theme.bindingCount(): number
	local count = 0
	for _ in bindings do
		count += 1
	end
	return count
end

function Theme.onChanged(fn: () -> ()): () -> ()
	table.insert(listeners, fn)
	return function()
		local index = table.find(listeners, fn)
		if index then
			table.remove(listeners, index)
		end
	end
end

function Theme.register(name: string, tokens: { [string]: any })
	Theme.Presets[name] = setmetatable(tokens, { __index = Dark })
end

function Theme.set(name: string)
	local preset = Theme.Presets[name]
	assert(preset, `Unknown theme "{name}"`)
	current = preset
	Theme.name = name
	refresh()
end

-- One accent for every theme this session, with hover and press shades derived from it; nil restores each
-- theme's own accent.
-- WCAG relative luminance, to pick the text colour that stays readable on an accent fill.
local function luminance(color: Color3): number
	local function channel(value: number): number
		return if value <= 0.03928 then value / 12.92 else ((value + 0.055) / 1.055) ^ 2.4
	end
	return 0.2126 * channel(color.R) + 0.7152 * channel(color.G) + 0.0722 * channel(color.B)
end

function Theme.setAccent(color: Color3?)
	if color == nil then
		overrides.Accent, overrides.AccentHover, overrides.AccentPress, overrides.OnAccent = nil, nil, nil, nil
	else
		assert(typeof(color) == "Color3", "Accent must be a Color3")
		overrides.Accent = color
		overrides.AccentHover = color:Lerp(Color3.new(1, 1, 1), 0.16)
		overrides.AccentPress = color:Lerp(Color3.new(0, 0, 0), 0.14)
		-- Navy on light accents, white on dark ones: whichever contrasts more with this fill.
		local navy = Color3.fromRGB(6, 28, 66)
		local onNavy = (luminance(color) + 0.05) / (luminance(navy) + 0.05)
		local onWhite = 1.05 / (luminance(color) + 0.05)
		overrides.OnAccent = if onNavy >= onWhite then navy else Color3.new(1, 1, 1)
	end
	refresh()
end

return Theme

end

-- Core/Util
loaders[nodes["Core/Util"]] = function(script, require)
local Util = {}

function Util.safeCall(fn: ((...any) -> ())?, ...: any)
	if not fn then
		return
	end
	task.spawn(function(...)
		local ok, err = xpcall(fn, debug.traceback, ...)
		if not ok then
			warn(`[MacUI] callback error: {err}`)
		end
	end, ...)
end

function Util.decimals(step: number): number
	local text = tostring(step)
	local dot = string.find(text, ".", 1, true)
	return if dot then #text - dot else 0
end

function Util.snap(value: number, min: number, max: number, step: number?): number
	local size = if step and step > 0 then step else 1
	local snapped = math.clamp(min + math.round((value - min) / size) * size, min, max)
	local factor = 10 ^ Util.decimals(size)
	return math.round(snapped * factor) / factor
end

function Util.format(value: number, step: number?): string
	return string.format(`%.{Util.decimals(step or 1)}f`, value)
end

function Util.merge(base: { [any]: any }, extra: { [any]: any }?): { [any]: any }
	local out = table.clone(base)
	for key, value in extra or {} do
		out[key] = value
	end
	return out
end

function Util.trim(text: string): string
	return (string.gsub(text, "^%s*(.-)%s*$", "%1"))
end

return Util

end

-- Data/UpdateLogs
loaders[nodes["Data/UpdateLogs"]] = function(script, require)
-- Current MacUI changes. Register once per log, when constructing its page.
return function(add, fix, remove)
	add("Reusable PrioritySelector with insert-and-shift ordering")
	add("Compact dropdown groups")
	add("Draggable mobile show/hide button")
	fix("Priority position popovers anchor to the selected chip without page reflow")
	fix("Feature popovers stay open while adjusting controls")
	remove("Legacy room-priority dropdown editor")
end

end

-- Overlays/CommandPalette
loaders[nodes["Overlays/CommandPalette"]] = function(script, require)
local Core = script.Parent.Parent.Core
local Theme = require(Core.Theme)
local Factory = require(Core.Factory)
local Animations = require(Core.Animations)
local Icons = require(Core.Icons)
local Input = require(Core.Input)
local Cleanup = require(Core.Cleanup)
local Shadow = require(Core.Shadow)

local HEADER, FOOTER, ROW, GAP, PAD = 52, 30, 42, 2, 6
local RADIUS = 16
local MOTION = 0.16

local CommandPalette = {}
CommandPalette.__index = CommandPalette

-- All geometry uses the foreground's safe viewport, at native pixel scale.
function CommandPalette.layout(area: Vector2, count: number)
	local width = math.min(560, math.floor(area.X * 0.9))
	local rows = math.clamp(count, 1, 7)
	local margin = math.min(12, math.floor(area.Y / 2))
	local height = math.min(420, area.Y - margin * 2, HEADER + FOOTER + 2 + PAD * 2 + rows * ROW + (rows - 1) * GAP)
	return {
		width = width,
		height = height,
		listHeight = math.max(0, height - HEADER - FOOTER - 2),
		x = math.round((area.X - width) / 2),
		y = math.clamp(math.round(area.Y * 0.18), margin, math.max(margin, area.Y - height - margin)),
	}
end

function CommandPalette.new(window)
	return setmetatable({ window = window, lastQuery = "" }, CommandPalette)
end

function CommandPalette:isOpen(): boolean
	return self.popup ~= nil
end

function CommandPalette:refresh()
	if self.closing then self.closing.finish() end
	if self.session then self.session.refresh() end
end

function CommandPalette:toggle()
	if self.popup then
		self.popup.close()
	else
		self:open()
	end
end

-- Window's existing shared listener handles keys; opening adds no global listener.
function CommandPalette:handleInput(input): boolean
	local session = self.session
	if not self.popup or not session then
		return false
	end
	local key = input.KeyCode
	if key == Enum.KeyCode.Escape then
		self.popup.close()
	elseif key == Enum.KeyCode.Down or (key == Enum.KeyCode.Tab and not Input.ctrlDown()) then
		session.highlight(math.min(session.selected + 1, #session.results), true)
	elseif key == Enum.KeyCode.Up then
		session.highlight(math.max(session.selected - 1, 1), true)
	elseif key == Enum.KeyCode.Return or key == Enum.KeyCode.KeypadEnter then
		session.activate(session.selected)
	else
		return false
	end
	return true
end

function CommandPalette:open(initial: string?)
	if self.destroyed then
		return
	end
	if self.popup then
		if initial ~= nil then
			self.session.query.Text = initial
		end
		self.session.query:CaptureFocus()
		return
	end
	if self.closing then
		self.closing.finish()
	end
	local window = self.window
	window:_buildAll()
	window.ctx.popups:closeAll()
	local registry = window.ctx.registry
	local cleanup = Cleanup.new()
	local session = { cleanup = cleanup, rows = {}, results = {}, selected = 0, open = true }
	self.session = session

	-- Dimming covers the visual viewport; controls respect CoreGui/device safe insets.
	local backdropGui = cleanup:add(Factory.new("ScreenGui", {
		Name = "CommandPaletteBackdrop",
		ResetOnSpawn = false,
		ScreenInsets = Enum.ScreenInsets.None,
		ClipToDeviceSafeArea = false,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		DisplayOrder = window.gui.DisplayOrder + 1,
		Parent = window.gui.Parent,
	}))
	local dim = Factory.new("Frame", {
		Name = "Dim",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Active = false,
		Interactable = false,
		Parent = backdropGui,
		Theme = { BackgroundColor3 = "Scrim" },
	})
	local foregroundGui = cleanup:add(Factory.new("ScreenGui", {
		Name = "CommandPaletteOverlay",
		ResetOnSpawn = false,
		ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		DisplayOrder = window.gui.DisplayOrder + 2,
		Parent = window.gui.Parent,
	}))
	local layer = Factory.new("Frame", {
		Name = "SafeArea",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Parent = foregroundGui,
	})
	session.layer, session.backdrop = layer, dim
	local position = Factory.new("Frame", {
		Name = "PalettePosition",
		BackgroundTransparency = 1,
		Active = true,
	})
	-- Sits behind the surface in the same wrapper, so it tracks the palette as its height changes.
	local shadow = cleanup:add(Shadow.new(position, {
		Radius = RADIUS, Spread = 40, Layers = 7, OffsetY = 16, Strength = 1.15,
	}))
	local surface = Factory.new("Frame", {
		Name = "CommandPalette",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = Theme.Glass.Overlay,
		ClipsDescendants = true,
		Active = true,
		ZIndex = 2,
		Parent = position,
		Theme = { BackgroundColor3 = "Palette" },
	}, { Factory.corner(RADIUS), Factory.stroke("PaletteBorder") })
	session.surface = surface

	Icons.create({ Icon = "magnifying-glass", Color = "TextSecondary" }, 18, {
		Position = UDim2.fromOffset(16, 17),
		Parent = surface,
	})
	local query = Factory.text({
		Name = "Query",
		ClassName = "TextBox",
		Position = UDim2.fromOffset(44, 0),
		Size = UDim2.new(1, -106, 0, HEADER),
		Text = initial or (if window.options.PalettePreserveQuery then self.lastQuery else ""),
		Typography = "Search",
		PlaceholderText = "Search features, settings and pages...",
		ClearTextOnFocus = false,
		TextTruncate = Enum.TextTruncate.None,
		ClipsDescendants = true,
		Parent = surface,
		Theme = { PlaceholderColor3 = "PalettePlaceholder" },
	})
	session.query = query
	Factory.text({
		Text = "ESC",
		Typography = "Hint",
		TextXAlignment = Enum.TextXAlignment.Center,
		Position = UDim2.new(1, -48, 0, 16),
		Size = UDim2.fromOffset(32, 20),
		BackgroundTransparency = 0,
		Parent = surface,
		Theme = { TextColor3 = "TextSecondary", BackgroundColor3 = "SurfaceHover" },
	}, { Factory.corner("XS") })
	Factory.new("Frame", {
		Position = UDim2.fromOffset(0, HEADER),
		Size = UDim2.new(1, 0, 0, 1),
		Parent = surface,
		Theme = { BackgroundColor3 = "PaletteDivider" },
	})
	local list = Factory.new("ScrollingFrame", {
		Name = "Results",
		Position = UDim2.fromOffset(0, HEADER + 1),
		BackgroundTransparency = 1,
		CanvasSize = UDim2.new(),
		ScrollingDirection = Enum.ScrollingDirection.Y,
		ScrollBarThickness = 3,
		VerticalScrollBarInset = Enum.ScrollBarInset.None,
		ClipsDescendants = true,
		Parent = surface,
		Theme = { ScrollBarImageColor3 = "Border" },
	})
	session.list = list
	Factory.new("Frame", {
		Position = UDim2.new(0, 0, 1, -FOOTER - 1),
		Size = UDim2.new(1, 0, 0, 1),
		Parent = surface,
		Theme = { BackgroundColor3 = "PaletteDivider" },
	})
	Factory.text({
		Text = "↑↓  Navigate     ↵  Open     Esc  Close",
		Typography = "Hint",
		TextXAlignment = Enum.TextXAlignment.Center,
		Position = UDim2.new(0, 8, 1, -FOOTER),
		Size = UDim2.new(1, -16, 0, FOOTER),
		Parent = surface,
		Theme = { TextColor3 = "TextSecondary" },
	})

	local function place()
		local geometry = CommandPalette.layout(layer.AbsoluteSize, #session.results)
		position.Size = UDim2.fromOffset(geometry.width, geometry.height)
		position.Position = UDim2.fromOffset(geometry.x, geometry.y)
		list.Size = UDim2.new(1, 0, 0, geometry.listHeight)
		for _, row in session.rows do
			if row:IsA("TextButton") then
				local available = math.max(0, geometry.width - PAD * 2 - 54 - row:GetAttribute("StatusWidth"))
				local titleWidth = math.floor(available * 0.55)
				row.Title.Size = UDim2.fromOffset(titleWidth, ROW)
				row.Path.Position = UDim2.fromOffset(42 + titleWidth + 8, 0)
				row.Path.Size = UDim2.fromOffset(math.max(0, available - titleWidth - 8), ROW)
			end
		end
	end
	session.highlight = function(index: number, scroll: boolean?)
		session.selected = if #session.results == 0 then 0 else math.clamp(index, 1, #session.results)
		for i, row in session.rows do
			if row:IsA("TextButton") then
				Animations.tween(row, { BackgroundTransparency = if i == session.selected then 0 else 1 }, 0.08)
			end
		end
		if scroll and session.selected > 0 then
			local top = PAD + (session.selected - 1) * (ROW + GAP)
			local y, view = list.CanvasPosition.Y, list.AbsoluteWindowSize.Y
			if top < y then
				list.CanvasPosition = Vector2.new(0, top)
			elseif top + ROW > y + view then
				list.CanvasPosition = Vector2.new(0, math.max(0, top + ROW - view))
			end
		end
	end
	session.activate = function(index: number)
		local entry = session.results[index]
		if entry and self.popup then
			self.popup.close()
			entry.activate()
		end
	end
	local function render()
		for _, row in session.rows do
			row:Destroy()
		end
		table.clear(session.rows)
		session.results = registry:search(query.Text, registry:count())
		for i, entry in session.results do
			local row = Factory.button({
				Name = "Result",
				Position = UDim2.fromOffset(PAD, PAD + (i - 1) * (ROW + GAP)),
				Size = UDim2.new(1, -PAD * 2, 0, ROW),
				Parent = list,
				Theme = { BackgroundColor3 = "PaletteSelected" },
			}, { Factory.corner("MD") })
			Icons.create(Icons.spec(entry.icon), 18, { Position = UDim2.fromOffset(12, 12), Parent = row })
			Factory.text({
				Name = "Title",
				Text = entry.title,
				Typography = "Feature",
				Position = UDim2.fromOffset(42, 0),
				Parent = row,
			})
			Factory.text({
				Name = "Path",
				Text = entry.subtitle or "",
				Typography = "Description",
				Parent = row,
				Theme = { TextColor3 = "TextSecondary" },
			})
			local state = entry.state and entry.state()
			local status = state or entry.shortcut
			row:SetAttribute("StatusWidth", if status then 64 else 0)
			if status then
				Factory.text({
					Text = status,
					Typography = "Description",
					TextXAlignment = Enum.TextXAlignment.Right,
					Position = UDim2.new(1, -72, 0, 0),
					Size = UDim2.fromOffset(60, ROW),
					Parent = row,
					Theme = { TextColor3 = "TextSecondary" },
				})
			end
			row.MouseEnter:Connect(function()
				if session.open then session.highlight(i) end
			end)
			row.Activated:Connect(function()
				session.activate(i)
			end)
			session.rows[i] = row
		end
		if #session.results == 0 then
			session.rows[1] = Factory.text({
				Text = if query.Text == "" then "Nothing to search yet" else `No results for "{query.Text}"`,
				TextXAlignment = Enum.TextXAlignment.Center,
				Position = UDim2.fromOffset(PAD, PAD),
				Size = UDim2.new(1, -PAD * 2, 0, ROW),
				Parent = list,
				Theme = { TextColor3 = "TextSecondary" },
			})
		end
		local count = math.max(1, #session.results)
		list.CanvasSize = UDim2.fromOffset(0, PAD * 2 + count * ROW + (count - 1) * GAP)
		place()
		list.CanvasPosition = Vector2.zero
		session.highlight(1)
	end
	session.refresh = render
	local changed = cleanup:connect(query:GetPropertyChangedSignal("Text"), render)
	render()

	local group
	local function fadeGroup()
		if not group then
			group = Factory.new("CanvasGroup", {
				Size = UDim2.fromScale(1, 1),
				BackgroundTransparency = 1,
				ZIndex = 2,
				Parent = position,
			}, { Factory.corner(RADIUS) })
			surface.Parent = group
		end
		return group
	end
	local managerFinish
	session.finish = function()
		if session.finished then return end
		session.finished = true
		if managerFinish then managerFinish() end
		cleanup:clean()
		if self.closing == session then self.closing = nil end
	end
	self.popup = window.ctx.popups:open({
		content = position,
		layer = layer,
		backdrop = dim,
		scale = 1,
		modal = true,
		place = place,
		onClose = function()
			session.open = false
			self.lastQuery = query.Text
			changed:Disconnect()
			query:ReleaseFocus()
			self.popup, self.session = nil, nil
			self.closing = session
			-- Retiring visuals must stop intercepting input before the fade ends.
			for _, inst in foregroundGui:GetDescendants() do
				if inst:IsA("GuiObject") then inst.Interactable = false end
			end
		end,
		onClosing = function(finish)
			managerFinish = finish
			if self.destroyed or window.destroyed or Animations.reducedMotion then
				session.finish()
				return
			end
			local fade = fadeGroup()
			Animations.tween(dim, { BackgroundTransparency = 1 }, MOTION)
			shadow:setVisible(false, MOTION)
			local tween = Animations.tween(fade, { GroupTransparency = 1 }, MOTION)
			cleanup:connect(tween.Completed, function(state)
				if state == Enum.PlaybackState.Completed then session.finish() end
			end)
		end,
	})
	if not Animations.reducedMotion then
		local fade = fadeGroup()
		shadow:setVisible(false)
		shadow:setVisible(true, MOTION)
		fade.GroupTransparency = 1
		fade.Position = UDim2.fromOffset(0, 8)
		Animations.tween(fade, { Position = UDim2.new() }, MOTION)
		local tween = Animations.tween(fade, { GroupTransparency = 0 }, MOTION)
		cleanup:connect(tween.Completed, function(state)
			if state == Enum.PlaybackState.Completed and session.open then
				surface.Parent = position
				group:Destroy()
				group = nil
			end
		end)
	end
	task.defer(function()
		if session.open then
			query:CaptureFocus()
			query.CursorPosition = #query.Text + 1
		end
	end)
end

function CommandPalette:Destroy()
	self.destroyed = true
	if self.popup then self.popup.close() end
	if self.closing then self.closing.finish() end
end

return CommandPalette

end

-- Overlays/Dialog
loaders[nodes["Overlays/Dialog"]] = function(script, require)
local Core = script.Parent.Parent.Core
local Theme = require(Core.Theme)
local Factory = require(Core.Factory)
local Util = require(Core.Util)
local PopupManager = require(script.Parent.PopupManager)
local Button = require(script.Parent.Parent.Components.Button)

local Dialog = {}

export type Options = {
	Title: string,
	Content: string?,
	ConfirmText: string?,
	CancelText: string?,
	Destructive: boolean?,
	WindowLocal: boolean?,
	OnConfirm: (() -> ())?,
	OnCancel: (() -> ())?,
}

function Dialog.confirm(popups, within: GuiObject, options: Options)
	local surface = PopupManager.surface(360, { Name = "Dialog" })
	local layer, dimmer, place
	local blocked = {}
	if options.WindowLocal then
		local zIndex = 1
		for _, child in within:GetChildren() do
			if child:IsA("GuiObject") then
				zIndex = math.max(zIndex, child.ZIndex + 1)
				blocked[child] = child.Interactable
				child.Interactable = false
			end
		end
		layer = Factory.new("Frame", { Name = "WindowModalLayer", Size = UDim2.fromScale(1, 1),
			BackgroundTransparency = 1, ZIndex = zIndex, Parent = within })
		layer:SetAttribute("NoWindowDrag", true)
		local corner = within:FindFirstChildOfClass("UICorner")
		dimmer = Factory.new("Frame", { Name = "WindowDimmer", Size = UDim2.fromScale(1, 1),
			BackgroundColor3 = Color3.fromRGB(0, 0, 0), BackgroundTransparency = 1, Parent = layer },
			{ Factory.new("UICorner", { CornerRadius = if corner then corner.CornerRadius else UDim.new(0, Theme.get("RadiusWindow")) }) })
		-- The window already supplies UIScale; relative geometry follows movement and resizing.
		surface.Size = UDim2.new(1, -24, 0, 0)
		Factory.new("UISizeConstraint", { MaxSize = Vector2.new(360, math.huge), Parent = surface })
		place = function()
			surface.AnchorPoint = Vector2.new(0.5, 0.5)
			surface.Position = UDim2.fromScale(0.5, 0.5)
		end
	end
	surface:FindFirstChildOfClass("UICorner").CornerRadius = UDim.new(0, 16)
	Factory.list(6).Parent = surface
	Factory.padding(18).Parent = surface

	Factory.text({
		Text = options.Title,
		Typography = "WindowTitle",
		Size = UDim2.new(1, 0, 0, 24),
		LayoutOrder = 1,
		Parent = surface,
	})
	if options.Content then
		Factory.text({
			Text = options.Content,
			TextWrapped = true,
			TextTruncate = Enum.TextTruncate.None,
			Size = UDim2.fromScale(1, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			LayoutOrder = 2,
			Parent = surface,
			Theme = { TextColor3 = "TextSecondary" },
		})
	end

	local actions = Factory.new("Frame", {
		Size = UDim2.new(1, 0, 0, 40),
		BackgroundTransparency = 1,
		LayoutOrder = 3,
		Parent = surface,
	}, {
		Factory.padding(12, 0, 0, 0),
		Factory.list(8, true, { HorizontalAlignment = Enum.HorizontalAlignment.Right }),
	})

	local popup
	local decided = false
	local function finish(confirmed: boolean)
		if decided then
			return
		end
		decided = true
		popup.close()
		Util.safeCall(if confirmed then options.OnConfirm else options.OnCancel)
	end

	local cancel = Button.make({ Text = options.CancelText or "Cancel", Variant = "Ghost", LayoutOrder = 1 })
	cancel.Parent = actions
	cancel.Activated:Connect(function()
		finish(false)
	end)

	local confirm = Button.make({
		Text = options.ConfirmText or "Confirm",
		-- A destructive confirmation is the one place a filled red button belongs.
		Variant = if options.Destructive then "Danger" else "Primary",
		LayoutOrder = 2,
	})
	confirm.Parent = actions
	confirm.Activated:Connect(function()
		finish(true)
	end)

	popup = popups:open({
		content = surface,
		within = within,
		placement = "center",
		modal = true,
		layer = layer,
		backdrop = dimmer,
		scale = if options.WindowLocal then 1 else nil,
		place = place,
		shadow = "Large",
		radius = 16,
		onClose = function()
			if layer then
				layer:Destroy()
				for child, interactable in blocked do
					if child.Parent == within then child.Interactable = interactable end
				end
			end
			if not decided then
				decided = true
				Util.safeCall(options.OnCancel)
			end
		end,
	})
	return popup
end

return Dialog

end

-- Overlays/Notifications
loaders[nodes["Overlays/Notifications"]] = function(script, require)
local Core = script.Parent.Parent.Core
local Theme = require(Core.Theme)
local Factory = require(Core.Factory)
local Animations = require(Core.Animations)
local Icons = require(Core.Icons)
local Interact = require(Core.Interact)
local Cleanup = require(Core.Cleanup)
local Util = require(Core.Util)

local WIDTH = 320
local MAX_VISIBLE = 4

local KINDS = {
	info = { "circle-i", "Accent" },
	success = { "circle-check", "Success" },
	warning = { "triangle-exclamation", "Warning" },
	error = { "circle-x", "Danger" },
}

local Notifications = {}
Notifications.__index = Notifications

export type Options = {
	Title: string,
	Content: string?,
	Duration: number?,
	Kind: ("info" | "success" | "warning" | "error")?,
	Actions: { { Text: string, Callback: (() -> ())? } }?,
}

function Notifications.new(gui: ScreenGui)
	local self = setmetatable({ cleanup = Cleanup.new(), active = {} }, Notifications)
	self.holder = self.cleanup:add(Factory.new("Frame", {
		Name = "Notifications",
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(1, -16, 1, -16),
		Size = UDim2.fromOffset(WIDTH, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ZIndex = 100,
		Parent = gui,
	}, {
		Factory.list(8, false, { VerticalAlignment = Enum.VerticalAlignment.Bottom }),
	}))
	self.uiScale = Factory.new("UIScale", { Parent = self.holder })
	return self
end

function Notifications:setScale(scale: number)
	self.uiScale.Scale = scale
end

function Notifications:notify(options: Options)
	local kind = KINDS[string.lower(options.Kind or "info")] or KINDS.info
	local order = (self.counter or 0) + 1
	self.counter = order

	local slot = Factory.new("Frame", {
		Name = "ToastRoot",
		Size = UDim2.new(1, 0, 0, 0),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ClipsDescendants = true,
		LayoutOrder = order,
		Parent = self.holder,
	})

	local card = Factory.new("Frame", {
		Name = "Surface",
		Size = UDim2.fromScale(1, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		Position = UDim2.fromOffset(WIDTH + 24, 0),
		BackgroundTransparency = Theme.Glass.Overlay,
		BorderSizePixel = 0,
		ClipsDescendants = true,
		Parent = slot,
		Theme = { BackgroundColor3 = "Palette" },
	}, {
		Factory.corner(12),
		Factory.new("UIStroke", {
			ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
			BorderStrokePosition = Enum.BorderStrokePosition.Inner,
			Thickness = 1,
			Theme = { Color = "PaletteBorder" },
		}),
		Factory.padding(12, 14),
	})

	local glyph = Icons.create({ Icon = kind[1], Color = kind[2] }, 18, {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromOffset(9, 10),
		Parent = card,
	})
	-- The icon lands a beat after the card, so the kind of message registers.
	local glyphScale = Factory.new("UIScale", { Scale = if Animations.reducedMotion then 1 else 0.6, Parent = glyph })
	local text = Factory.new("Frame", {
		Position = UDim2.fromOffset(28, 0),
		Size = UDim2.new(1, -52, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
		Parent = card,
	}, { Factory.list(3) })
	Factory.text({
		Text = options.Title,
		Typography = "Section",
		Size = UDim2.new(1, 0, 0, 18),
		Parent = text,
	})
	if options.Content then
		Factory.text({
			Text = options.Content,
			Typography = "Description",
			TextWrapped = true,
			TextTruncate = Enum.TextTruncate.None,
			Size = UDim2.fromScale(1, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			LayoutOrder = 2,
			Parent = text,
			Theme = { TextColor3 = "TextSecondary" },
		})
	end

	local duration = options.Duration or 4
	-- Drains while the toast is on screen, so it is clear when it will leave by itself.
	local timer
	if duration > 0 and not Animations.reducedMotion then
		timer = Factory.new("Frame", {
			Name = "Timer",
			AnchorPoint = Vector2.new(0, 1),
			Position = UDim2.new(0, 0, 1, 7),
			Size = UDim2.new(1, 0, 0, 2),
			BackgroundTransparency = 0.45,
			Parent = card,
			Theme = { BackgroundColor3 = kind[2] },
		}, { Factory.corner(1) })
	end

	local closed = false
	-- Bumped whenever the countdown is paused, restarted or retired, so stale timers do nothing.
	local countdown = 0
	local function close()
		if closed then
			return
		end
		closed = true
		countdown += 1
		local index = table.find(self.active, close)
		if index then
			table.remove(self.active, index)
		end
		local height = math.round(slot.AbsoluteSize.Y / math.max(self.uiScale.Scale, 0.01))
		slot.AutomaticSize = Enum.AutomaticSize.None
		slot.Size = UDim2.new(1, 0, 0, height)
		Animations.tween(card, { Position = UDim2.fromOffset(WIDTH + 24, 0) }, Theme.Motion.Notify, Enum.EasingStyle.Quad)
		local tween = Animations.tween(slot, { Size = UDim2.new(1, 0, 0, 0) }, Theme.Motion.Notify)
		if tween then
			tween.Completed:Once(function()
				slot:Destroy()
			end)
		else
			slot:Destroy()
		end
	end

	if options.Actions then
		local row = Factory.new("Frame", {
			Size = UDim2.new(1, 0, 0, 26),
			BackgroundTransparency = 1,
			LayoutOrder = 3,
			Parent = text,
		}, { Factory.list(6, true), Factory.padding(6, 0, 0, 0) })
		row.AutomaticSize = Enum.AutomaticSize.Y
		for i, action in options.Actions do
			local button = require(script.Parent.Parent.Components.Button).make({
				Text = action.Text,
				Variant = if i == 1 then "Primary" else "Secondary",
				Height = 24,
				LayoutOrder = i,
			})
			button.Parent = row
			button.Activated:Connect(function()
				Util.safeCall(action.Callback)
				close()
			end)
		end
	end

	local closeButton = Factory.button({
		Name = "Close",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, 3, 0, -3),
		Size = UDim2.fromOffset(24, 24),
		Parent = card,
		Theme = { BackgroundColor3 = "SurfaceHover" },
	}, { Factory.corner("SM") })
	Icons.create({ Icon = "x", Color = "TextMuted" }, 14, {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Parent = closeButton,
	})
	Interact.fill(closeButton, Interact.Looks.Quiet)
	closeButton.Activated:Connect(close)

	-- The countdown waits while the pointer rests on the toast, then resumes with what was left.
	local remaining, startedAt = duration, nil
	local function resume()
		if closed or duration <= 0 or startedAt then
			return
		end
		countdown += 1
		local mine = countdown
		startedAt = os.clock()
		if timer then
			Animations.tween(timer, { Size = UDim2.new(0, 0, 0, 2) }, remaining, Enum.EasingStyle.Linear)
		end
		task.delay(remaining, function()
			if mine == countdown then
				close()
			end
		end)
	end
	local function pause()
		if closed or not startedAt then
			return
		end
		countdown += 1
		remaining = math.max(0.6, remaining - (os.clock() - startedAt))
		startedAt = nil
		if timer then
			-- Re-applying the current size cancels the running tween and holds the bar where it is.
			Animations.tween(timer, { Size = timer.Size })
		end
	end
	card.MouseEnter:Connect(pause)
	card.MouseLeave:Connect(resume)

	task.defer(function()
		if closed then
			return
		end
		local height = math.round(card.AbsoluteSize.Y / math.max(self.uiScale.Scale, 0.01))
		local tween = Animations.tween(slot, { Size = UDim2.new(1, 0, 0, height) }, Theme.Motion.Notify)
		Animations.tween(card, { Position = UDim2.fromOffset(0, 0) }, Theme.Motion.Notify, Enum.EasingStyle.Quint)
		Animations.tween(glyphScale, { Scale = 1 }, Theme.Motion.Notify + 0.12, Enum.EasingStyle.Back)
		local function fit()
			if not closed then
				slot.AutomaticSize = Enum.AutomaticSize.Y
				slot.Size = UDim2.new(1, 0, 0, 0)
			end
		end
		if tween then
			tween.Completed:Once(fit)
		else
			fit()
		end
	end)

	table.insert(self.active, close)
	while #self.active > MAX_VISIBLE do
		self.active[1]()
	end

	resume()
	return close
end

function Notifications:count(): number
	return #self.active
end

function Notifications:Destroy()
	self.cleanup:clean()
end

return Notifications

end

-- Overlays/PopupManager
loaders[nodes["Overlays/PopupManager"]] = function(script, require)
local Core = script.Parent.Parent.Core
local Theme = require(Core.Theme)
local Factory = require(Core.Factory)
local Animations = require(Core.Animations)
local Input = require(Core.Input)
local Cleanup = require(Core.Cleanup)
local Shadow = require(Core.Shadow)

local MARGIN = 8
-- While a popup fades it sits in a CanvasGroup this much larger on every side, so its 1px outline is not clipped.
local FADE_PAD = 2
-- A popup starts slightly small and grows to size; it shrinks back the same amount as it leaves.
local POP = 0.97

local PopupManager = {}
PopupManager.__index = PopupManager

export type Policy = {
	OpenOn: "Click"?,
	CloseOnOutsideClick: boolean?,
	CloseOnEscape: boolean?,
	CloseOnMouseLeave: false?,
	CloseOnInteraction: false?,
}

export type Options = {
	content: GuiObject,
	anchor: GuiObject?,
	within: GuiObject?,
	align: "left" | "right" | nil,
	placement: "below" | "center" | nil,
	gap: number?,
	modal: boolean?,
	dismissible: boolean?,
	onClose: (() -> ())?,
	layer: GuiObject?,
	backdrop: GuiObject?,
	scale: number?,
	place: ((any) -> ())?,
	onClosing: ((() -> ()) -> ())?,
	owner: any?,
	group: string?,
	regions: { GuiObject }?,
	policy: Policy?,
	shadow: ("Small" | "Medium" | "Large" | false)?, -- drop shadow preset; false for none
	radius: number?, -- corner radius of the content, so the shadow follows it
}

function PopupManager.new(gui: ScreenGui)
	local self = setmetatable({
		stack = {},
		closing = {},
		scale = 1,
		cleanup = Cleanup.new(),
	}, PopupManager)

	self.layer = self.cleanup:add(Factory.new("Frame", {
		Name = "Overlay",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		ZIndex = 50,
		Parent = gui,
	}))

	self.cleanup:add(Input.listen(function(input)
		return self:_input(input)
	end))
	return self
end

function PopupManager:_input(input: InputObject): boolean
	local top = self.stack[#self.stack]
	if not top then
		return false
	end

	if input.KeyCode == Enum.KeyCode.Escape then
		if top.closeOnEscape then
			top.close()
		end
		return true
	end

	if Input.isPointer(input) then
		local point = Input.position(input)
		-- Use the stack at InputBegan; callbacks may open/close overlays during this input.
		local stack = table.clone(self.stack)
		for i = #stack, 1, -1 do
			local popup = stack[i]
			if not popup.open then continue end
			local inside = Input.inside(popup.frame, point) or (popup.anchor and Input.inside(popup.anchor, point))
			for _, region in popup.regions do
				inside = inside or (region.Parent ~= nil and Input.inside(region, point))
			end
			if inside or not popup.closeOnOutsideClick then
				break
			end
			popup.close()
			if popup.modal then break end
		end
	end
	return false
end

function PopupManager:_place(popup)
	local frame, layer = popup.frame, popup.layer
	local size = frame.AbsoluteSize
	local bounds = layer.AbsoluteSize
	local x, y

	if popup.placement == "center" then
		local within = popup.within or layer
		local pos, area = within.AbsolutePosition - layer.AbsolutePosition, within.AbsoluteSize
		x = pos.X + (area.X - size.X) / 2
		y = pos.Y + math.min(area.Y * 0.16, math.max(area.Y - size.Y, 0) / 2)
	elseif popup.anchor then
		local pos, area = popup.anchor.AbsolutePosition - layer.AbsolutePosition, popup.anchor.AbsoluteSize
		local gap = (popup.gap or 6) * self.scale
		x = if popup.align == "right" then pos.X + area.X - size.X else pos.X
		y = pos.Y + area.Y + gap
		if y + size.Y > bounds.Y - MARGIN and pos.Y - gap - size.Y >= MARGIN then
			y = pos.Y - gap - size.Y
		end
	else
		x, y = (bounds.X - size.X) / 2, (bounds.Y - size.Y) / 2
	end

	x = math.clamp(x, MARGIN, math.max(MARGIN, bounds.X - size.X - MARGIN))
	y = math.clamp(y, MARGIN, math.max(MARGIN, bounds.Y - size.Y - MARGIN))
	local fade = popup.fade
	if fade then
		-- Mid-fade the popup rides inside its fade group, which is what gets positioned.
		fade.Position = UDim2.fromOffset(math.round(x) - FADE_PAD, math.round(y) - FADE_PAD)
		fade.Size = UDim2.fromOffset(size.X + FADE_PAD * 2, size.Y + FADE_PAD * 2)
	else
		frame.Position = UDim2.fromOffset(math.round(x), math.round(y))
	end
end

function PopupManager:open(options: Options)
	local policy = options.policy or {}
	-- ponytail: feature popovers are click-only; hover/interaction dismissal needs a separate policy.
	assert(policy.OpenOn == nil or policy.OpenOn == "Click", "Popover.OpenOn must be Click")
	assert(policy.CloseOnMouseLeave == nil or policy.CloseOnMouseLeave == false, "Popovers stay open on mouse leave")
	assert(policy.CloseOnInteraction == nil or policy.CloseOnInteraction == false, "Popovers stay open during interaction")
	for _, key in { "CloseOnOutsideClick", "CloseOnEscape" } do
		assert(policy[key] == nil or type(policy[key]) == "boolean", `Popover.{key} must be a boolean`)
	end
	local owner = options.owner
	if not owner and options.anchor then
		for i = #self.stack, 1, -1 do
			if options.anchor:IsDescendantOf(self.stack[i].frame) then
				owner = self.stack[i]
				break
			end
		end
	end
	if options.group then
		for _, existing in table.clone(self.stack) do
			if existing.group == options.group then existing.close() end
		end
	end
	local cleanup = Cleanup.new()
	local frame = options.content
	local popup = {
		frame = frame,
		anchor = options.anchor,
		within = options.within,
		align = options.align,
		placement = options.placement,
		gap = options.gap,
		modal = options.modal == true,
		dismissible = options.dismissible ~= false,
		closeOnOutsideClick = options.dismissible ~= false and policy.CloseOnOutsideClick ~= false,
		closeOnEscape = options.dismissible ~= false and policy.CloseOnEscape ~= false,
		owner = owner,
		group = options.group,
		regions = options.regions or {},
		open = true,
	}

	local layer = options.layer or self.layer
	popup.layer = layer
	local parent = layer
	-- Later popups (a dropdown inside an inspector) and their shadows stack above earlier ones.
	local depth = #self.stack * 2
	local scrim
	if popup.modal then
		scrim = cleanup:add(Factory.button({
			Size = UDim2.fromScale(1, 1),
			BackgroundTransparency = 1,
			ZIndex = depth + 1,
			Parent = layer,
			Theme = { BackgroundColor3 = "Scrim" },
		}))
		Animations.tween(options.backdrop or scrim, { BackgroundTransparency = 0.55 }, Theme.Motion.Popup)
		-- Dismiss only on InputBegan through the manager, never on a drag's release.
		parent = scrim
	end

	local scale = options.scale or self.scale
	local uiScale = Factory.new("UIScale", { Scale = if options.scale then scale else scale * POP, Parent = frame })
	popup.uiScale = uiScale
	popup.fixedScale = options.scale ~= nil
	frame.AnchorPoint = Vector2.zero
	frame.ZIndex = if popup.modal then 2 else depth + 2
	frame.Parent = parent
	cleanup:add(frame)

	-- Popups in a caller's own layer (window-local dialogs, the command palette) handle their own depth cues.
	local shadow, shadowHost
	if options.shadow ~= false and not options.layer then
		shadowHost = cleanup:add(Factory.new("Frame", {
			Name = "PopupShadow",
			BackgroundTransparency = 1,
			Interactable = false,
			ZIndex = frame.ZIndex - 1,
			Parent = parent,
		}))
		local config = table.clone(Shadow.Presets[options.shadow or "Medium"] or Shadow.Presets.Medium)
		config.Radius = options.radius or 12
		shadow = cleanup:add(Shadow.new(shadowHost, config))
	end
	local function syncShadow()
		if shadowHost then
			local origin, position, size = parent.AbsolutePosition, frame.AbsolutePosition, frame.AbsoluteSize
			shadowHost.Position = UDim2.fromOffset(position.X - origin.X, position.Y - origin.Y)
			shadowHost.Size = UDim2.fromOffset(size.X, size.Y)
		end
	end

	local function place()
		if popup.open then
			if options.place then
				options.place(popup)
			else
				self:_place(popup)
			end
		end
		syncShadow()
	end
	cleanup:connect(frame:GetPropertyChangedSignal("AbsoluteSize"), place)
	cleanup:connect(frame:GetPropertyChangedSignal("AbsolutePosition"), syncShadow)
	cleanup:connect(layer:GetPropertyChangedSignal("AbsoluteSize"), place)
	cleanup:connect(layer:GetPropertyChangedSignal("AbsolutePosition"), place)
	if popup.anchor then
		cleanup:connect(popup.anchor:GetPropertyChangedSignal("AbsolutePosition"), place)
		cleanup:connect(popup.anchor:GetPropertyChangedSignal("AbsoluteSize"), place)
	end
	if popup.within then
		cleanup:connect(popup.within:GetPropertyChangedSignal("AbsolutePosition"), place)
		cleanup:connect(popup.within:GetPropertyChangedSignal("AbsoluteSize"), place)
	end
	place()

	-- Popups with a fixed scale or their own closing sequence animate themselves; the rest fade here.
	local animated = not popup.fixedScale and options.onClosing == nil and options.place == nil

	-- Text inside a persistent CanvasGroup is resampled, so the popup only lives in one while it fades.
	local function wrap(transparency: number): CanvasGroup
		local fade = popup.fade
		if fade then
			return fade
		end
		local size, position = frame.AbsoluteSize, frame.Position
		fade = cleanup:add(Factory.new("CanvasGroup", {
			Name = "PopupFade",
			BackgroundTransparency = 1,
			GroupTransparency = transparency,
			Position = UDim2.fromOffset(position.X.Offset - FADE_PAD, position.Y.Offset - FADE_PAD),
			Size = UDim2.fromOffset(size.X + FADE_PAD * 2, size.Y + FADE_PAD * 2),
			ZIndex = frame.ZIndex,
			Parent = parent,
		}))
		frame.Position = UDim2.fromOffset(FADE_PAD, FADE_PAD)
		frame.Parent = fade
		popup.fade = fade
		return fade
	end
	local function unwrap()
		local fade = popup.fade
		if not fade then
			return
		end
		popup.fade = nil
		frame.Position = UDim2.fromOffset(fade.Position.X.Offset + FADE_PAD, fade.Position.Y.Offset + FADE_PAD)
		frame.Parent = parent
		fade:Destroy()
	end

	if animated and not Animations.reducedMotion then
		local fade = wrap(1)
		Animations.tween(uiScale, { Scale = scale }, Theme.Motion.Popup)
		if shadow then
			shadow:setVisible(false)
			shadow:setVisible(true, Theme.Motion.Popup)
		end
		local tween = Animations.tween(fade, { GroupTransparency = 0 }, Theme.Motion.Fade, Enum.EasingStyle.Quad)
		if tween then
			tween.Completed:Once(function(state)
				if state == Enum.PlaybackState.Completed and popup.open then
					unwrap()
				end
			end)
		else
			unwrap()
		end
	elseif not popup.fixedScale then
		Animations.tween(uiScale, { Scale = scale }, Theme.Motion.Popup)
	end

	function popup.close()
		if not popup.open then
			return
		end
		popup.open = false
		for _, child in table.clone(self.stack) do
			if child.owner == popup then child.close() end
		end
		local index = table.find(self.stack, popup)
		if index then
			table.remove(self.stack, index)
		end
		if options.onClose then
			options.onClose()
		end
		local finished = false
		local function finish()
			if finished then
				return
			end
			finished = true
			self.closing[popup] = nil
			cleanup:clean()
		end
		if options.onClosing then
			self.closing[popup] = finish
			options.onClosing(finish)
		elseif animated and not Animations.reducedMotion then
			self.closing[popup] = finish
			-- A retiring popup must not take clicks meant for what is under it.
			frame.Interactable = false
			local fade = wrap(0)
			if shadow then
				shadow:setVisible(false, Theme.Motion.Fade)
			end
			if scrim then
				Animations.tween(options.backdrop or scrim, { BackgroundTransparency = 1 }, Theme.Motion.Fade)
			end
			Animations.tween(uiScale, { Scale = scale * POP }, Theme.Motion.Fade, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
			local tween = Animations.tween(fade, { GroupTransparency = 1 }, Theme.Motion.Fade, Enum.EasingStyle.Quad)
			if tween then
				tween.Completed:Once(finish)
			else
				finish()
			end
		else
			finish()
		end
	end

	table.insert(self.stack, popup)
	if popup.anchor then
		local function checkAnchor()
			local node = popup.anchor
			while node do
				if (node:IsA("GuiObject") and not node.Visible) or (node:IsA("ScreenGui") and not node.Enabled) then
					popup.close()
					return
				end
				node = node.Parent
			end
			if not popup.anchor:IsDescendantOf(game) then popup.close() end
		end
		cleanup:connect(popup.anchor.AncestryChanged, checkAnchor)
		local node = popup.anchor
		while node do
			if node:IsA("GuiObject") then
				cleanup:connect(node:GetPropertyChangedSignal("Visible"), checkAnchor)
			elseif node:IsA("ScreenGui") then
				cleanup:connect(node:GetPropertyChangedSignal("Enabled"), checkAnchor)
			end
			node = node.Parent
		end
	end
	return popup
end

function PopupManager:setScale(scale: number)
	self.scale = scale
	for _, popup in self.stack do
		if not popup.fixedScale then
			Animations.tween(popup.uiScale, { Scale = scale })
		end
	end
end

function PopupManager:closeAll()
	for i = #self.stack, 1, -1 do
		local popup = self.stack[i]
		if popup then popup.close() end
	end
end

function PopupManager:isOpen(): boolean
	return #self.stack > 0
end

-- A floating surface with the palette styling, used by dropdowns, inspectors and dialogs.
-- Glass that floats over other UI: nearly solid, since nothing blurs the controls beneath it.
function PopupManager.surface(width: number, props: { [string]: any }?): Frame
	local frame = Factory.new("Frame", {
		Size = UDim2.fromOffset(width, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = Theme.Glass.Overlay,
		Active = true,
		Theme = { BackgroundColor3 = "Palette" },
	}, {
		Factory.corner(12),
		Factory.stroke("PaletteBorder"),
	})
	for key, value in props or {} do
		frame[key] = value
	end
	return frame
end

function PopupManager:Destroy()
	self:closeAll()
	for _, finish in table.clone(self.closing) do
		finish()
	end
	self.cleanup:clean()
end

return PopupManager

end

-- Window/Account
loaders[nodes["Window/Account"]] = function(script, require)
local Players = game:GetService("Players")
local Core = script.Parent.Parent.Core
local Factory = require(Core.Factory)
local Icons = require(Core.Icons)

local Account = {}

export type Options = {
	Enabled: boolean?,
	-- Legacy identity overrides are accepted; the active Roblox player stays authoritative.
	UseLocalPlayer: boolean?,
	DisplayName: string?,
	Subtitle: string?,
}

function Account.resolve(options)
	assert(options.Account == nil or type(options.Account) == "table", "Account must be a table")
	local config = options.Account or {}
	for _, key in { "Enabled", "UseLocalPlayer" } do
		assert(config[key] == nil or type(config[key]) == "boolean", `Account.{key} must be a boolean`)
	end
	for _, key in { "DisplayName", "Subtitle" } do
		assert(config[key] == nil or type(config[key]) == "string", `Account.{key} must be a string`)
	end
	assert(options.Title == nil or type(options.Title) == "string", "Title must be a string")
	assert(options.Subtitle == nil or type(options.Subtitle) == "string", "Subtitle must be a string")
	local player = Players.LocalPlayer
	return {
		enabled = config.Enabled ~= false,
		player = player,
		username = if player then player.Name else nil,
		displayName = if player then player.DisplayName else nil,
		userId = if player then player.UserId else nil,
		subtitle = "Account",
		avatars = {},
		listeners = {},
	}
end

-- Only presentation values belong in profile UI or its search metadata.
function Account.presentation(window)
	local account = window.account
	local censored = account.censored ~= false
	local username = if account.username then `@{account.username}` else "Unavailable in this session"
	return {
		censored = censored,
		title = if censored then "Hidden User" else account.username or "Account",
		displayName = if censored then "Hidden User" else account.displayName or "Account unavailable",
		username = if censored then "@hidden" else username,
		userId = if censored then "Hidden" elseif account.userId then tostring(account.userId) else "Unavailable in this session",
		subtitle = "Account",
		sessionDescription = if censored then "Account" elseif account.username then `Signed in as {username}` else "Open Play mode to view your account",
		image = if censored then "" else account.thumbnail or "",
	}
end

function Account.observe(window, fn)
	local listeners = window.account.listeners
	table.insert(listeners, fn)
	fn(Account.presentation(window))
	return function()
		local index = table.find(listeners, fn)
		if index then table.remove(listeners, index) end
	end
end

function Account.refresh(window, refreshSearch: boolean?)
	local data = Account.presentation(window)
	for avatar in window.account.avatars do
		avatar.Image = data.image
		avatar.Fallback.Visible = data.image == ""
	end
	for _, fn in table.clone(window.account.listeners) do fn(data) end
	-- Refresh after bindings have updated the searchable profile cards.
	if refreshSearch then
		if window.sidebar then window.sidebar:_filter(window.sidebar.query.Text) end
		if window.palette then window.palette:refresh() end
	end
end

function Account.initialize(window, store)
	local _, enabled = store:define("AutoCensorUser", true)
	window.account.censored = enabled
	window.cleanup:add(store:observe("AutoCensorUser", function(value)
		window.account.censored = value ~= false
		Account.refresh(window, true)
	end))
	window.cleanup:add(function() table.clear(window.account.listeners) end)
end

-- Shared player portrait for the sidebar and account page.
function Account.avatar(window, size: number, cleanup)
	local account = window.account
	local avatar = Factory.new("ImageLabel", {
		Name = "Avatar",
		Size = UDim2.fromOffset(size, size),
		Image = Account.presentation(window).image,
		ScaleType = Enum.ScaleType.Crop,
		Theme = { BackgroundColor3 = "SurfaceActive" },
	}, { Factory.new("UICorner", { CornerRadius = UDim.new(1, 0) }) })
	Icons.create({ Icon = "person", Color = "TextPrimary" }, math.floor(size / 2), {
		Name = "Fallback",
		Visible = avatar.Image == "",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Parent = avatar,
	})
	account.avatars[avatar] = true
	cleanup:add(function() account.avatars[avatar] = nil end)
	return avatar
end

function Account.loadThumbnail(window)
	local account = window.account
	if not account.userId or account.userId <= 0 then return end
	task.spawn(function()
		local ok, content, ready = pcall(Players.GetUserThumbnailAsync, Players, account.userId,
			Enum.ThumbnailType.HeadShot, Enum.ThumbnailSize.Size420x420)
		if window.destroyed or not ok or not ready or type(content) ~= "string" or content == "" then return end
		account.thumbnail = content
		Account.refresh(window)
	end)
end

function Account.build(page)
	local window = page.window
	page.empty.Visible = false
	local hero = Factory.new("Frame", {
		Name = "AccountIdentity",
		Size = UDim2.new(1, 0, 0, 154),
		BackgroundTransparency = 1,
		LayoutOrder = 0,
		Parent = page.content,
	}, { Factory.list(6, false, { HorizontalAlignment = Enum.HorizontalAlignment.Center }), Factory.padding(10, 0, 10, 0) })
	local avatar = Account.avatar(window, 80, page.cleanup)
	avatar.LayoutOrder = 1
	avatar.Parent = hero
	local name = Factory.text({ Name = "DisplayName", Typography = "WindowTitle", TextXAlignment = Enum.TextXAlignment.Center,
		Size = UDim2.new(1, 0, 0, 24), LayoutOrder = 2, Parent = hero })
	local identifier = Factory.text({ Name = "Identifier", Typography = "Description", TextXAlignment = Enum.TextXAlignment.Center,
		Size = UDim2.new(1, 0, 0, 18), LayoutOrder = 3, Parent = hero, Theme = { TextColor3 = "TextSecondary" } })
	local profile = page:AddSection({ Title = "Profile" })
	local values = {}
	local rows = { { "Display name", "displayName" }, { "Username", "username" }, { "User ID", "userId" } }
	for i, data in rows do
		local row = Factory.new("Frame", {
			Name = data[1], Size = UDim2.new(1, 0, 0, 44), BackgroundTransparency = 1,
			LayoutOrder = i, Parent = profile.container,
		})
		local fields = Factory.new("Frame", { Name = "Fields", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Parent = row },
			{ Factory.padding(0, 14), Factory.list(12, true) })
		Factory.text({ Text = data[1], Size = UDim2.new(0, 0, 1, 0), Parent = fields, LayoutOrder = 1 }, { Factory.fill() })
		values[data[2]] = Factory.text({ Name = "Value", Typography = "Description", TextXAlignment = Enum.TextXAlignment.Right,
			Size = UDim2.new(0.6, 0, 1, 0), Parent = fields, LayoutOrder = 2, Theme = { TextColor3 = "TextSecondary" } })
		if i > 1 then
			Factory.new("Frame", { Name = "Divider", Position = UDim2.fromOffset(14, 0), Size = UDim2.new(1, -28, 0, 1),
				BackgroundTransparency = 0.45, Parent = row, Theme = { BackgroundColor3 = "Border" } })
		end
	end
	page.cleanup:add(Account.observe(window, function(data)
		name.Text, identifier.Text = data.title, data.username
		for key, label in values do label.Text = data[key] end
	end))
end

return Account

end

-- Window/DragResize
loaders[nodes["Window/DragResize"]] = function(script, require)
local Core = script.Parent.Parent.Core
local Factory = require(Core.Factory)
local Input = require(Core.Input)
local Icons = require(Core.Icons)
local UserInputService = game:GetService("UserInputService")

local DragResize = {}

-- Query the rendered stack in screen pixels, in the same space as InputObject.Position.
function DragResize.target(window, point: Vector2): GuiObject?
	local container = window.gui:FindFirstAncestorWhichIsA("BasePlayerGui")
	if not container then return nil end
	for _, hit in container:GetGuiObjectsAtPosition(math.round(point.X), math.round(point.Y)) do
		if hit == window.frame or hit:IsDescendantOf(window.frame) then return hit end
		-- Ignore inert, transparent layout wrappers, but never drag through another visible surface.
		if hit.Active or hit.BackgroundTransparency < 1 or hit:IsA("GuiButton") or hit:IsA("TextBox")
			or hit:IsA("TextLabel") or hit:IsA("ImageLabel") or hit:GetAttribute("NoWindowDrag") or hit:GetAttribute("DragBlock") then
			return nil
		end
	end
	return nil
end

function DragResize.canDrag(window, target: GuiObject?, point: Vector2, touch: boolean): boolean
	if not target or (target ~= window.frame and not target:IsDescendantOf(window.frame)) then return false end
	local node = target
	while node do
		if node:GetAttribute("NoWindowDrag") or node:GetAttribute("DragBlock") or node:IsA("TextBox")
			or (node:IsA("GuiButton") and (touch or node:GetAttribute("NoWindowDrag") ~= false)) then
			return false
		end
		if node:IsA("ScrollingFrame") and node.ScrollingEnabled then
			-- Touch pans content; mouse may drag blank content, except the scrollbar gutter.
			if touch then return false end
			local pos, size = node.AbsolutePosition, node.AbsoluteSize
			local thickness = node.ScrollBarThickness * window.scale
			local vertical = node.AbsoluteCanvasSize.Y > node.AbsoluteWindowSize.Y
			local horizontal = node.AbsoluteCanvasSize.X > node.AbsoluteWindowSize.X
			local left = node.VerticalScrollBarPosition == Enum.VerticalScrollBarPosition.Left
			if (vertical and (if left then point.X < pos.X + thickness else point.X >= pos.X + size.X - thickness))
				or (horizontal and point.Y >= pos.Y + size.Y - thickness) then return false end
		end
		if node == window.frame then return true end
		node = node.Parent
	end
	return false
end

-- One controller per window; permanent listeners are never re-created by a gesture or page change.
function DragResize.drag(window)
	local controller = {}
	function controller.stop()
		controller.candidate = nil
		if window.stopDrag == controller.stop then window.stopDrag = nil end
	end
	function controller:begin(input)
		if window.destroyed or not window.options.Draggable or not window.visible or window.maximized or window.stopDrag or not Input.isPointer(input) then return false end
		local point = Input.position(input)
		local touch = input.UserInputType == Enum.UserInputType.Touch
		if touch and window.options.MobileTouchDrag == false then return false end
		local target = DragResize.target(window, point)
		if not DragResize.canDrag(window, target, point, touch) then return false end
		-- Root UIScale changes size; only scaled ancestors change Position units.
		local root, parentScale = window.root, Vector2.new(1, 1)
		local logical = Vector2.new(root.Size.X.Offset, root.Size.Y.Offset) * window.uiScale.Scale
		if logical.X > 0 and logical.Y > 0 and root.AbsoluteSize.X > 0 and root.AbsoluteSize.Y > 0 then
			parentScale = root.AbsoluteSize / logical
		end
		self.candidate = { input = input, point = point, position = window.position, parentScale = parentScale,
			threshold = if touch then 8 else 4, dragging = false }
		window.stopDrag = controller.stop
		return false
	end
	function controller:move(input)
		local drag = self.candidate
		if not drag or (if drag.input.UserInputType == Enum.UserInputType.Touch then input ~= drag.input
			else input.UserInputType ~= Enum.UserInputType.MouseMovement) then return end
		if input.UserInputState == Enum.UserInputState.Cancel then controller.stop() return end
		local point = Input.position(input)
		if not drag.dragging and (point - drag.point).Magnitude < drag.threshold then return end
		drag.dragging = true
		window.position = drag.position + (point - drag.point) / drag.parentScale
		window:_apply(false)
	end
	function controller:finish(input)
		local drag = self.candidate
		if not drag or (input ~= drag.input and not (drag.input.UserInputType == Enum.UserInputType.MouseButton1
			and input.UserInputType == Enum.UserInputType.MouseButton1)) then return end
		controller.stop()
	end
	window.cleanup:add(Input.listen(function(input)
		if input.UserInputType ~= Enum.UserInputType.Touch then return controller:begin(input) end
		return false
	end))
	window.cleanup:connect(UserInputService.TouchStarted, function(input) controller:begin(input) end)
	window.cleanup:connect(UserInputService.InputChanged, function(input) controller:move(input) end)
	window.cleanup:connect(UserInputService.InputEnded, function(input) controller:finish(input) end)
	window.cleanup:connect(UserInputService.WindowFocusReleased, controller.stop)
	window.cleanup:add(controller.stop)
	return controller
end

function DragResize.resize(window, frame: GuiObject)
	local grip = Factory.button({
		Name = "ResizeGrip",
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(1, -1, 1, -1),
		Size = UDim2.fromOffset(24, 24),
		ZIndex = 20,
		Parent = frame,
	})
	grip:SetAttribute("NoWindowDrag", true)
	Icons.create({ Icon = "square-corner-line-small", Color = "TextMuted" }, 14, {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Rotation = 90,
		TextTransparency = 0.4,
		Parent = grip,
	})

	window.cleanup:connect(grip.InputBegan, function(input)
		if window.destroyed or not window.visible or not window.options.Resizable or window.maximized or window.minimized
			or not grip.Visible or not Input.isPointer(input) then
			return
		end
		if window.stopDrag then
			local candidate = window.dragController and window.dragController.candidate
			if not candidate or candidate.input ~= input then return end
			window.stopDrag() -- The grip owns this input, even if the window listener ran first.
		end
		local startPoint = Input.position(input)
		local root = window.root
		local startSize = Vector2.new(root.Size.X.Offset, root.Size.Y.Offset)
		local actual = root.AbsoluteSize
		if startSize.X <= 0 or startSize.Y <= 0 or actual.X <= 0 or actual.Y <= 0 then return end
		local scale = actual / startSize -- Includes root UIScale and any scaled ancestors, exactly once.
		local startPos, anchor = window.position, root.AnchorPoint
		local ownScale = window.uiScale.Scale
		window.stopDrag = Input.drag(input, function(point)
			local size = startSize + (point - startPoint) / scale
			window.size = Vector2.new(math.round(math.max(window.minSize.X, size.X)), math.round(math.max(window.minSize.Y, size.Y)))
			window.position = startPos + (window.size - startSize) * anchor * ownScale
			window:_apply(false)
		end, function()
			window.stopDrag = nil
		end)
	end)
	window.cleanup:add(function()
		if window.stopDrag then window.stopDrag() end
	end)
	return grip
end

return DragResize

end

-- Window/MobileLauncher
loaders[nodes["Window/MobileLauncher"]] = function(script, require)
local Core = script.Parent.Parent.Core
local Factory = require(Core.Factory)
local Icons = require(Core.Icons)
local Theme = require(Core.Theme)
local Animations = require(Core.Animations)
local Cleanup = require(Core.Cleanup)
local Input = require(Core.Input)

local SIZE, MARGIN = 48, 12
local MobileLauncher = {}
MobileLauncher.__index = MobileLauncher

function MobileLauncher.new(window)
	local self = setmetatable({ window = window, cleanup = Cleanup.new() }, MobileLauncher)
	self.gui = self.cleanup:add(Factory.new("ScreenGui", {
		Name = "MacUILauncher", ResetOnSpawn = false,
		ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		DisplayOrder = window.gui.DisplayOrder + 3, Parent = window.gui.Parent,
	}))
	self.area = Factory.new("Frame", { Name = "SafeArea", Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1, Parent = self.gui })
	self.root = Factory.new("Frame", { Name = "Launcher", Size = UDim2.fromOffset(SIZE, SIZE),
		BackgroundTransparency = 1, Parent = self.area })
	for _, spread in { 4, 8 } do
		Factory.new("Frame", { Name = "Shadow", AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.new(0.5, 0, 0.5, 3), Size = UDim2.fromOffset(SIZE + spread, SIZE + spread),
			BackgroundTransparency = 0.94, Interactable = false, Parent = self.root,
			Theme = { BackgroundColor3 = "Shadow" },
		}, { Factory.new("UICorner", { CornerRadius = UDim.new(1, 0) }) })
	end
	local button = Factory.button({ Name = "ToggleMacUI", Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 0.08, ZIndex = 2, Parent = self.root,
		Theme = { BackgroundColor3 = "Palette" },
	}, { Factory.new("UICorner", { CornerRadius = UDim.new(1, 0) }), Factory.stroke("PaletteBorder", 0.2) })
	self.button = button
	self.icon = Icons.create({ Icon = "sidebar", Color = "TextPrimary" }, 22, {
		AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Parent = button,
	})
	self.cleanup:connect(button.InputBegan, function(input)
		if self.stopDrag or not Input.isPointer(input) then return end
		self.pointer, self.suppressActivation = input, false
		local origin = Input.position(input)
		local position = Vector2.new(self.root.Position.X.Offset, self.root.Position.Y.Offset)
		self.stopDrag = Input.drag(input, function(point)
			local delta = point - origin
			if not self.suppressActivation and delta.Magnitude < 8 then return end
			self.suppressActivation = true
			self:_move(position + delta)
		end, function()
			if input.UserInputState ~= Enum.UserInputState.End then self.suppressActivation = true end
			self.stopDrag = nil
		end)
	end)
	self.cleanup:connect(button.Activated, function(input)
		if input and input.UserInputType == Enum.UserInputType.Touch and input ~= self.pointer then return end
		if self.suppressActivation and (not input or Input.isPointer(input)) then return end
		window:Toggle()
	end)
	self.cleanup:add(function() if self.stopDrag then self.stopDrag() end end)
	self.cleanup:connect(button:GetPropertyChangedSignal("GuiState"), function()
		Theme.bind(button, { BackgroundColor3 = if button.GuiState == Enum.GuiState.Press then "SurfaceActive"
			elseif button.GuiState == Enum.GuiState.Hover then "SurfaceHover" else "Palette" })
		Animations.tween(button, { BackgroundTransparency = if button.GuiState == Enum.GuiState.Idle then 0.08 else 0 }, Theme.Motion.Hover)
	end)
	local function viewportChanged()
		if self.stopDrag then self.stopDrag() end
		self:_place()
	end
	self.cleanup:connect(self.area:GetPropertyChangedSignal("AbsoluteSize"), viewportChanged)
	self.cleanup:connect(self.area:GetPropertyChangedSignal("AbsolutePosition"), viewportChanged)
	self.cleanup:connect(window.root:GetPropertyChangedSignal("AbsoluteSize"), function() self:_place() end)
	self:_place()
	self:refresh()
	return self
end

function MobileLauncher:_move(position: Vector2)
	local size = self.area.AbsoluteSize
	local x = math.round(math.clamp(position.X, 0, math.max(0, size.X - SIZE)))
	local y = math.round(math.clamp(position.Y, 0, math.max(0, size.Y - SIZE)))
	self.offset = Vector2.new(x, y)
	self.root.Position = UDim2.fromOffset(x, y)
end

function MobileLauncher:_place()
	local area, window = self.area, self.window
	local size = area.AbsoluteSize
	if size.X < SIZE or size.Y < SIZE then return end
	if self.offset then self:_move(self.offset) return end
	local marginX, marginY = math.min(MARGIN, (size.X - SIZE) / 2), math.min(MARGIN, (size.Y - SIZE) / 2)
	local left, right = marginX, size.X - SIZE - marginX
	local preferred = if window.options.MobileTogglePosition == "Left" then left else right
	local other = if preferred == left then right else left
	local pos, bounds = window.root.AbsolutePosition - area.AbsolutePosition, window.root.AbsoluteSize
	local selected
	for _, fraction in { 0.5, 0.25, 0.75 } do
		local y = math.clamp(math.round(size.Y * fraction - SIZE / 2), marginY, size.Y - SIZE - marginY)
		for _, x in { preferred, other } do
			local candidate = Vector2.new(math.round(x), math.round(y))
			selected = selected or candidate
			if x + SIZE <= pos.X or x >= pos.X + bounds.X or y + SIZE <= pos.Y or y >= pos.Y + bounds.Y then
				self.root.Position = UDim2.fromOffset(candidate.X, candidate.Y)
				return
			end
		end
	end
	-- If the window fills the viewport, the higher DisplayOrder keeps the launcher reachable.
	self.root.Position = UDim2.fromOffset(selected.X, selected.Y)
end

function MobileLauncher:refresh()
	self.button:SetAttribute("WindowVisible", self.window.visible)
	Icons.tint(self.icon, if self.window.visible then "TextPrimary" else "TextSecondary")
end

function MobileLauncher:Destroy()
	self.cleanup:clean()
end

return MobileLauncher

end

-- Window/Page
loaders[nodes["Window/Page"]] = function(script, require)
local Core = script.Parent.Parent.Core
local Theme = require(Core.Theme)
local Factory = require(Core.Factory)
local Animations = require(Core.Animations)
local Cleanup = require(Core.Cleanup)
local Section = require(script.Parent.Section)
local Display = require(script.Parent.Parent.Components.Display)

-- How far a page rises as it settles into place.
local RISE = 10

local Page = {}
Page.__index = Page

export type Options = {
	Id: string?,
	Title: string,
	Description: string?,
	Icon: any?,
	Badge: string?,
	Group: number?,
	Keywords: string?,
	Aliases: (string | { string })?,
	Build: ((any) -> ())?,
	Sidebar: boolean?,
	Footer: boolean?, -- pinned below the scrolling list, at the bottom of the sidebar
	Parent: string?, -- nested page: the sidebar keeps this parent page highlighted
}

function Page.new(window, options: Options)
	local self = setmetatable({
		window = window,
		options = options,
		id = options.Id or string.lower(options.Title),
		sections = {},
		order = 0,
		cleanup = Cleanup.new(),
	}, Page)

	self.ctx = setmetatable({
		searchId = `page:{self.id}`,
		searchPath = options.Title,
		pageTitle = options.Title,
		locate = function(target: GuiObject, after: (() -> ())?)
			window:SelectPage(self.id)
			task.defer(function()
				self:ScrollTo(target)
				if after then
					after()
				end
			end)
		end,
	}, { __index = window.ctx })

	self.scroller = self.cleanup:add(Factory.new("ScrollingFrame", {
		Name = self.id,
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		CanvasSize = UDim2.new(),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		ScrollingDirection = Enum.ScrollingDirection.Y,
		ScrollBarThickness = 4,
		ScrollBarImageTransparency = 0.3,
		VerticalScrollBarInset = Enum.ScrollBarInset.Always,
		Visible = false,
		Parent = window.body,
		Theme = { ScrollBarImageColor3 = "Border" },
	}))

	self.content = Factory.new("Frame", {
		Name = "Content",
		Size = UDim2.fromScale(1, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
		Parent = self.scroller,
	}, {
		Factory.list(12),
		Factory.padding(4, 12, 16, 12),
	})

	self.empty = Display.empty({
		Icon = "three-stacked-squares-tilted",
		Title = "Nothing here yet",
		Hint = "Sections added to this page will show up here.",
		Height = 160,
	})
	self.empty.LayoutOrder = 100000
	self.empty.Parent = self.content

	self.cleanup:add(window.ctx.registry:add({
		id = `page:{self.id}`,
		kind = "page",
		title = options.Title,
		subtitle = "Page",
		keywords = `{options.Description or ""} {options.Keywords or ""}`,
		aliases = options.Aliases,
		icon = options.Icon or "circle",
		activate = function()
			window:SelectPage(self.id)
		end,
	}))

	return self
end

function Page:AddSection(options: Section.Options?)
	self.empty.Visible = false
	local section = Section.new(self, options or {})
	table.insert(self.sections, section)
	return section
end

function Page:GetSections()
	return table.clone(self.sections)
end

function Page:CardCount(): number
	local count = 0
	for _, section in self.sections do
		count += #section.cards
	end
	return count
end

function Page:ScrollTo(target: GuiObject)
	local scroller = self.scroller
	local scale = self.window.ctx.scale()
	local offset = (target.AbsolutePosition.Y - scroller.AbsolutePosition.Y) / scale
	local goal = math.max(0, scroller.CanvasPosition.Y + offset - 24)
	local maxY = math.max(0, (scroller.AbsoluteCanvasSize.Y - scroller.AbsoluteWindowSize.Y) / scale)
	Animations.tween(scroller, { CanvasPosition = Vector2.new(0, math.min(goal, maxY)) }, Theme.Motion.Expand)
end

-- Lazy pages pass Build = function(page) ... end; it runs once, on first open or first search.
function Page:EnsureBuilt()
	local build = self.options.Build
	if build and not self.built then
		self.built = true
		local ok, err = xpcall(build, debug.traceback, self)
		if not ok then
			warn(`[MacUI] page "{self.id}" failed to build: {err}`)
		end
	end
end

function Page:_show(visible: boolean)
	if visible then
		self:EnsureBuilt()
	end
	self.scroller.Visible = visible
	-- The page rises into place while the window fades it in (see Window:_revealPage).
	Animations.tween(self.scroller, { Position = UDim2.fromOffset(0, if visible and not Animations.reducedMotion then RISE else 0) })
	if visible then
		Animations.tween(self.scroller, { Position = UDim2.new() }, Theme.Motion.Page)
	end
end

function Page:SetTitle(title: string)
	self.options.Title = title
	self.ctx.pageTitle = title
	self.ctx.searchPath = title
	for _, section in self.sections do
		section.ctx.searchPath = if section.options.Title then `{title} › {section.options.Title}` else title
		for _, card in section.cards do
			card:SetTitle(card.options.Title)
			self.window.ctx.registry:update(card.registryKey, { subtitle = section.ctx.searchPath })
		end
	end
	self.window.ctx.registry:update(`page:{self.id}`, { title = title })
	self.window:_pageChanged(self)
end

function Page:SetBadge(text: string?)
	self.options.Badge = text
	self.window:_pageChanged(self)
end

function Page:Destroy()
	for i = #self.sections, 1, -1 do
		self.sections[i]:Destroy()
	end
	self.cleanup:clean()
	self.window:_removePage(self)
end

return Page

end

-- Window/Section
loaders[nodes["Window/Section"]] = function(script, require)
local Core = script.Parent.Parent.Core
local Theme = require(Core.Theme)
local Factory = require(Core.Factory)
local Cleanup = require(Core.Cleanup)
local Card = require(script.Parent.Parent.Components.Card)

local GRID_GAP = 10
local MIN_TILE = 220
local TILE_HEIGHT = 104

local Section = {}
Section.__index = Section

export type Options = {
	Title: string?,
	Description: string?,
	Layout: "List" | "Grid" | nil,
	Columns: number?,
}

function Section.new(page, options: Options)
	local self = setmetatable({
		page = page,
		ctx = page.ctx,
		options = options,
		cards = {},
		order = 0,
		grid = options.Layout == "Grid",
		cleanup = Cleanup.new(),
		visible = true,
	}, Section)

	page.order += 1
	self.ctx = setmetatable({
		searchId = `{page.ctx.searchId}/section:{page.order}`,
		searchPath = if options.Title then `{page.ctx.searchPath} › {options.Title}` else page.ctx.searchPath,
	}, { __index = page.ctx })
	self.Instance = self.cleanup:add(Factory.new("Frame", {
		Name = options.Title or "Section",
		Size = UDim2.fromScale(1, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
		LayoutOrder = page.order,
		Parent = page.content,
	}, { Factory.list(8) }))

	if options.Title or options.Description then
		local head = Factory.new("Frame", {
			Size = UDim2.fromScale(1, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			BackgroundTransparency = 1,
			LayoutOrder = 1,
			Parent = self.Instance,
		}, { Factory.list(2), Factory.padding(6, 4, 0, 4) })

		if options.Title then
			-- A quiet caption: the rows it introduces carry the weight, not the label above them.
			self.titleLabel = Factory.text({
				Text = options.Title,
				Typography = "SectionHeader",
				Size = UDim2.new(1, 0, 0, 16),
				LayoutOrder = 1,
				Parent = head,
				Theme = { TextColor3 = "TextSecondary" },
			})
		end
		if options.Description then
			Factory.text({
				Text = options.Description,
				Typography = "Description",
				TextWrapped = true,
				TextTruncate = Enum.TextTruncate.None,
				Size = UDim2.fromScale(1, 0),
				AutomaticSize = Enum.AutomaticSize.Y,
				LayoutOrder = 2,
				Parent = head,
				Theme = { TextColor3 = "TextMuted" },
			})
		end
	end

	if self.grid then
		self.container = Factory.new("Frame", {
			Name = "Grid",
			Size = UDim2.fromScale(1, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			BackgroundTransparency = 1,
			LayoutOrder = 2,
			Parent = self.Instance,
		})
		self.gridLayout = Factory.new("UIGridLayout", {
			CellPadding = UDim2.fromOffset(GRID_GAP, GRID_GAP),
			CellSize = UDim2.fromOffset(MIN_TILE, TILE_HEIGHT),
			SortOrder = Enum.SortOrder.LayoutOrder,
			Parent = self.container,
		})
		self.cleanup:connect(self.container:GetPropertyChangedSignal("AbsoluteSize"), function()
			self:_fitGrid()
		end)
		self:_fitGrid()
	else
		-- On an Acrylic window the group is a frosted pane over the glass, edged by its rim.
		local glass = self.ctx.glass == true
		local rim = if glass then Factory.rim() else nil
		self.container = Factory.new("Frame", {
			Name = "Group",
			Size = UDim2.fromScale(1, 0),
			BackgroundTransparency = if glass then Theme.Glass.Pane else 0.04,
			AutomaticSize = Enum.AutomaticSize.Y,
			LayoutOrder = 2,
			Parent = self.Instance,
			Theme = { BackgroundColor3 = "Surface" },
		}, {
			Factory.corner(Theme.get("RadiusCard")),
			Factory.list(0),
			rim,
		})
		if rim then
			-- Hosts that clear the group's fill to run edge to edge (Auto Play's editor) clear its rim with it;
			-- otherwise their own panels would sit on top of the outline.
			local container = self.container
			self.cleanup:connect(container:GetPropertyChangedSignal("BackgroundTransparency"), function()
				rim.Enabled = container.BackgroundTransparency < 1
			end)
		end
	end

	return self
end

function Section:_fitGrid()
	local scale = self.ctx.scale()
	local width = self.container.AbsoluteSize.X / scale
	if width <= 0 then
		return
	end
	local columns = self.options.Columns or math.clamp(math.floor((width + GRID_GAP) / (MIN_TILE + GRID_GAP)), 1, 3)
	local cell = math.floor((width - GRID_GAP * (columns - 1)) / columns)
	self.gridLayout.CellSize = UDim2.fromOffset(cell, TILE_HEIGHT)
end

-- Rebuilds row dividers so only visible neighbours are separated.
function Section:_refresh()
	if self.grid then
		return
	end
	local shown = 0
	for _, card in self.cards do
		local line = card.Instance:FindFirstChild("RowDivider")
		if card.visible then
			shown += 1
		end
		if card.visible and shown > 1 then
			if not line then
				Factory.new("Frame", {
					Name = "RowDivider",
					AnchorPoint = Vector2.new(0.5, 0),
					Position = UDim2.fromScale(0.5, 0),
					-- Inset to the same 14px gutter as the row text.
					Size = UDim2.new(1, -28, 0, 1),
					BackgroundTransparency = 0.45,
					LayoutOrder = 0,
					Parent = card.Instance,
					Theme = { BackgroundColor3 = "Border" },
				})
			end
		elseif line then
			line:Destroy()
		end
	end
	self.container.Visible = shown > 0
end

function Section:AddCard(options): any
	local card = Card.new(self, options)
	table.insert(self.cards, card)
	self:_refresh()
	return card
end

function Section:AddToggleDropdownGroup(options): any
	local group = Card.newDropdownGroup(self, options)
	table.insert(self.cards, group)
	self:_refresh()
	return group
end

-- Section-level elements live in a header-less host card that follows the element's visibility and lifetime.
local function hosted(section, method: string, defaultTitle: string, options)
	options = table.clone(options or {})
	local host = section:AddCard({ Title = options.Title or defaultTitle, Searchable = false })
	host.header.Visible = false
	host.content:FindFirstChildOfClass("UIPadding").PaddingTop = UDim.new(0, Theme.get("SpacingMedium"))
	local ok, element = pcall(host[method], host, options)
	if not ok then host:Destroy(); error(element, 3) end
	local setVisible, onDestroy = element.SetVisible, element.onDestroy
	element.SetVisible = function(control, visible)
		setVisible(control, visible)
		host:SetVisible(visible)
	end
	element.onDestroy = function(control)
		onDestroy(control)
		host:Destroy()
	end
	return element
end

function Section:AddPrioritySelector(options): any
	return hosted(self, "AddPrioritySelector", "Priority", options)
end

function Section:AddUpdateLog(options): any
	return hosted(self, "AddUpdateLog", "Update Logs", options)
end

function Section:_forget(card)
	local index = table.find(self.cards, card)
	if index then
		table.remove(self.cards, index)
	end
	self:_refresh()
end

function Section:GetCards()
	return table.clone(self.cards)
end

function Section:SetVisible(visible: boolean)
	self.visible = visible
	self.Instance.Visible = visible
end

function Section:Destroy()
	for i = #self.cards, 1, -1 do
		self.cards[i]:Destroy()
	end
	self.cleanup:clean()
	local index = table.find(self.page.sections, self)
	if index then
		table.remove(self.page.sections, index)
	end
end

return Section

end

-- Window/Sidebar
loaders[nodes["Window/Sidebar"]] = function(script, require)
local Core = script.Parent.Parent.Core
local Theme = require(Core.Theme)
local Factory = require(Core.Factory)
local Animations = require(Core.Animations)
local Cleanup = require(Core.Cleanup)
local Icons = require(Core.Icons)
local Interact = require(Core.Interact)
local Account = require(script.Parent.Account)
local Display = require(script.Parent.Parent.Components.Display)

local ROW = 36
local INSET = 8
local ROW_PADDING = 12
local ICON = 16
local GAP = 12
local PROFILE_ICON = 32
local LIGHT = 13
-- The lights keep their native 13px size; an invisible target this large sits over each one.
local LIGHT_HIT = 21
local SEARCH_Y = 40
local PROFILE_Y = 78
local NAV_Y = PROFILE_Y + 48 + 8
local BOTTOM = 6
-- Space above the pinned rows: a hairline plus breathing room.
local FOOTER_TOP = 9
local FADE = 22

local Sidebar = {}
Sidebar.__index = Sidebar

local function navigationRow(parent, name, order)
	return Factory.button({
		Name = name,
		Size = UDim2.new(1, 0, 0, ROW),
		LayoutOrder = order,
		Parent = parent,
		Theme = { BackgroundColor3 = "SurfaceActive" },
	}, {
		Factory.corner(Theme.get("RadiusControl") - 1),
		Factory.padding(0, ROW_PADDING),
		Factory.list(GAP, true, { HorizontalAlignment = Enum.HorizontalAlignment.Right }),
	})
end

function Sidebar.new(window, parent: GuiObject, options)
	local self = setmetatable({
		window = window,
		rows = {},
		cleanup = Cleanup.new(),
		selected = nil,
		results = {},
		resultIndex = 0,
	}, Sidebar)

	local radius = Theme.get("RadiusWindow")
	self.alpha = options.Transparency or 0
	self.activeAlpha = if options.Glass then Theme.Glass.Selection else 0
	local panel = self.cleanup:add(Factory.new("Frame", {
		Name = "Sidebar",
		Size = UDim2.new(0, options.Width, 1, 0),
		BackgroundTransparency = 1,
		Parent = parent,
	}))
	self.Instance = panel
	-- One fill, rounded on the window's corners and cut square on the right by the clip, so the corners
	-- stay rounded outside the fade CanvasGroup without a second translucent layer overlapping the glass.
	local backdrop = Factory.new("Frame", {
		Name = "Backdrop",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		ClipsDescendants = true,
		Interactable = false,
		ZIndex = 0,
		Parent = panel,
	})
	self.fill = Factory.new("Frame", {
		Name = "Fill",
		Size = UDim2.new(1, radius, 1, 0),
		BackgroundTransparency = self.alpha,
		Parent = backdrop,
		Theme = { BackgroundColor3 = "Sidebar" },
	}, { Factory.corner(radius) })

	Factory.new("Frame", {
		Name = "Divider",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.fromScale(1, 0),
		Size = UDim2.new(0, 1, 1, 0),
		BackgroundTransparency = 0.3,
		ZIndex = 2,
		Parent = panel,
		Theme = { BackgroundColor3 = "Border" },
	})

	self.dragZone = Factory.new("Frame", {
		Name = "DragZone",
		Position = UDim2.fromOffset(80, 0),
		Size = UDim2.new(1, -80, 0, SEARCH_Y - 4),
		BackgroundTransparency = 1,
		Active = true,
		Parent = panel,
	})

	self:_buildLights(panel)
	self:_buildSearch(panel)
	self:_buildProfile(panel, options)

	self.list = Factory.new("ScrollingFrame", {
		Name = "Navigation",
		Position = UDim2.fromOffset(0, NAV_Y),
		Size = UDim2.new(1, 0, 1, -NAV_Y - 6),
		BackgroundTransparency = 1,
		CanvasSize = UDim2.new(),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		ScrollingDirection = Enum.ScrollingDirection.Y,
		ScrollBarThickness = 0,
		Parent = panel,
	}, {
		Factory.list(1),
		Factory.padding(0, INSET, INSET, INSET),
	})

	-- Shared highlight that slides between rows on page change. Lives behind the list, outside its layout.
	self.pillLayer = Factory.new("Frame", {
		Name = "SelectionLayer",
		Position = self.list.Position,
		Size = self.list.Size,
		BackgroundTransparency = 1,
		ClipsDescendants = true,
		Parent = panel,
	})
	self.list.ZIndex = 2
	self.pill = Factory.new("Frame", {
		Name = "Selection",
		Size = UDim2.new(1, -INSET * 2, 0, ROW),
		Position = UDim2.fromOffset(INSET, 0),
		BackgroundTransparency = self.activeAlpha,
		Visible = false,
		Parent = self.pillLayer,
		Theme = { BackgroundColor3 = "SurfaceActive" },
	}, { Factory.corner(Theme.get("RadiusControl") - 1) })
	if options.Glass then
		-- Inside the pill: the selection layer clips at the list's top edge, where the first row sits flush,
		-- and would cut an outer rim's brightest line.
		local rim = Factory.rim()
		rim.BorderStrokePosition = Enum.BorderStrokePosition.Inner
		rim.Parent = self.pill
	end
	-- Pages marked Footer stay pinned here, reachable however long the list above grows.
	self.footer = Factory.new("Frame", {
		Name = "Footer",
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 0, 1, -BOTTOM),
		Size = UDim2.new(1, 0, 0, 0),
		BackgroundTransparency = 1,
		Visible = false,
		Parent = panel,
	})
	Factory.new("Frame", {
		Name = "Rule",
		Position = UDim2.fromOffset(INSET + ROW_PADDING, 0),
		Size = UDim2.new(1, -(INSET + ROW_PADDING) * 2, 0, 1),
		BackgroundTransparency = 0.5,
		Parent = self.footer,
		Theme = { BackgroundColor3 = "Border" },
	})
	self.footerList = Factory.new("Frame", {
		Name = "Pinned",
		Position = UDim2.fromOffset(0, FOOTER_TOP),
		Size = UDim2.new(1, 0, 1, -FOOTER_TOP),
		BackgroundTransparency = 1,
		Parent = self.footer,
	}, { Factory.list(1), Factory.padding(0, INSET) })

	-- The list has no scrollbar; an edge that fades out says there is more in that direction.
	self.fadeAlpha = self.alpha
	local function fade(name: string, top: boolean)
		return Factory.new("Frame", {
			Name = name,
			AnchorPoint = Vector2.new(0, if top then 0 else 1),
			Size = UDim2.new(1, -1, 0, FADE),
			BackgroundTransparency = 1,
			Interactable = false,
			ZIndex = 3,
			Parent = panel,
			Theme = { BackgroundColor3 = "Sidebar" },
		}, {
			Factory.new("UIGradient", {
				Rotation = 90,
				Transparency = if top then NumberSequence.new(0, 1) else NumberSequence.new(1, 0),
			}),
		})
	end
	self.fadeTop, self.fadeBottom = fade("FadeTop", true), fade("FadeBottom", false)
	self:_layoutRegions()

	local function updateScrolling()
		local canvas, view = self.list.AbsoluteCanvasSize.Y, self.list.AbsoluteWindowSize.Y
		-- A fitted nav list is background between rows, not a touch scrolling surface.
		self.list.ScrollingEnabled = canvas > view
		local offset = self.list.CanvasPosition.Y * (self.window.scale or 1)
		local above, below = offset > 1, canvas - view - offset > 1
		Animations.tween(self.fadeTop, { BackgroundTransparency = if above then self.fadeAlpha else 1 }, Theme.Motion.Hover)
		Animations.tween(self.fadeBottom, { BackgroundTransparency = if below then self.fadeAlpha else 1 }, Theme.Motion.Hover)
	end
	self.updateScrolling = updateScrolling
	self.cleanup:connect(self.list:GetPropertyChangedSignal("CanvasPosition"), function()
		self:_placePill(false)
		updateScrolling()
	end)
	self.cleanup:connect(self.list:GetPropertyChangedSignal("AbsoluteSize"), function()
		self:_placePill(false)
	end)
	self.cleanup:connect(self.list:GetPropertyChangedSignal("AbsoluteCanvasSize"), updateScrolling)
	self.cleanup:connect(self.list:GetPropertyChangedSignal("AbsoluteWindowSize"), updateScrolling)
	updateScrolling()
	self.cleanup:connect(self.list:FindFirstChildOfClass("UIListLayout"):GetPropertyChangedSignal("AbsoluteContentSize"), function()
		self:_placePill(false)
	end)

	self.noResults = Factory.text({
		Text = "No matches",
		Size = UDim2.new(1, 0, 0, ROW),
		Visible = false,
		LayoutOrder = 1e6,
		Parent = self.list,
		Theme = { TextColor3 = "TextMuted" },
	}, { Factory.padding(0, ROW_PADDING) })

	return self
end

function Sidebar:_buildLights(panel: Frame)
	local holder = Factory.new("Frame", {
		Name = "WindowControls",
		Position = UDim2.fromOffset(16, 15),
		Size = UDim2.fromOffset(LIGHT * 3 + 16, LIGHT),
		BackgroundTransparency = 1,
		Active = true,
		Parent = panel,
	}, { Factory.list(8, true) })
	self.windowControls = holder
	holder:SetAttribute("Hovered", false)

	local specs = {
		{ "Close", Color3.fromRGB(255, 95, 87), Color3.fromRGB(106, 31, 25), {
			{ 0, 3, 7, 1, 45 }, { 0, 3, 7, 1, -45 },
		}, function()
			self.window:Hide()
		end },
		{ "Minimize", Color3.fromRGB(254, 188, 46), Color3.fromRGB(132, 88, 0), {
			{ 0, 3, 7, 1, 0 },
		}, function()
			self.window:SetMinimized(not self.window.minimized)
		end },
		{ "Maximize", Color3.fromRGB(40, 200, 64), Color3.fromRGB(0, 99, 19), {
			-- Mirrored arrowheads and short shafts, with a clear gap between arrows.
			{ 0, 0, 3, 1, 0 }, { 0, 0, 1, 3, 0 }, { 0, 1, 3, 1, 45 },
			{ 4, 6, 3, 1, 0 }, { 6, 4, 1, 3, 0 }, { 4, 5, 3, 1, 45 },
		}, function()
			self.window:ToggleMaximize()
		end },
	}

	local symbols = {}
	for i, spec in specs do
		local light = Factory.button({
			Name = spec[1],
			Size = UDim2.fromOffset(LIGHT, LIGHT),
			BackgroundTransparency = 0,
			BackgroundColor3 = spec[2],
			LayoutOrder = i,
			Parent = holder,
		}, {
			Factory.new("UICorner", { CornerRadius = UDim.new(1, 0) }),
		})
		-- Reaches past the light on every side, so a near miss (or a fingertip) still lands.
		local hit = Factory.button({
			Name = "Hit",
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromOffset(LIGHT_HIT, LIGHT_HIT),
			ZIndex = 2,
			Parent = light,
		})
		local symbol = Factory.new("Frame", {
			Name = "Symbol",
			Position = UDim2.fromOffset(3, 3),
			Size = UDim2.fromOffset(7, 7),
			BackgroundTransparency = 1,
			Visible = false,
			Parent = light,
		})
		for _, line in spec[4] do
			Factory.new("Frame", {
				Size = UDim2.fromOffset(line[3], line[4]),
				Position = UDim2.fromOffset(line[1], line[2]),
				Rotation = line[5],
				BackgroundColor3 = spec[3],
				Parent = symbol,
			})
		end
		table.insert(symbols, symbol)
		if i == 3 then
			light.Visible = self.window.options.Maximizable == true
		end
		local function paintPress()
			local pressed = light.GuiState == Enum.GuiState.Press or hit.GuiState == Enum.GuiState.Press
			local color = if pressed then spec[2]:Lerp(Color3.new(), 0.18) else spec[2]
			Animations.tween(light, { BackgroundColor3 = color }, Theme.Motion.Press)
		end
		self.cleanup:connect(light:GetPropertyChangedSignal("GuiState"), paintPress)
		self.cleanup:connect(hit:GetPropertyChangedSignal("GuiState"), paintPress)
		self.cleanup:connect(light.Activated, spec[5])
		self.cleanup:connect(hit.Activated, spec[5])
	end

	self.cleanup:connect(holder:GetAttributeChangedSignal("Hovered"), function()
		for _, symbol in symbols do
			symbol.Visible = holder:GetAttribute("Hovered") == true
		end
	end)
	self.cleanup:connect(holder.MouseEnter, function()
		holder:SetAttribute("Hovered", true)
	end)
	self.cleanup:connect(holder.MouseLeave, function()
		holder:SetAttribute("Hovered", false)
	end)
	self.cleanup:connect(self.window.root:GetPropertyChangedSignal("Visible"), function()
		if not self.window.root.Visible then
			holder:SetAttribute("Hovered", false)
		end
	end)
end

function Sidebar:_buildSearch(panel: Frame)
	local box = Factory.new("Frame", {
		Name = "Search",
		Position = UDim2.fromOffset(10, SEARCH_Y),
		Size = UDim2.new(1, -20, 0, 32),
		Parent = panel,
		Theme = { BackgroundColor3 = "SurfaceActive" },
	}, { Factory.corner("MD") })
	box.BackgroundTransparency = 0.35
	local stroke = Factory.stroke("Border", 1)
	stroke.Parent = box

	Icons.create({ Icon = "magnifying-glass", Color = "TextMuted" }, 15, {
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 10, 0.5, 0),
		Parent = box,
	})

	local query = Factory.text({
		ClassName = "TextBox",
		Name = "Query",
		Position = UDim2.fromOffset(32, 0),
		Size = UDim2.new(1, -40, 1, 0),
		Text = "",
		PlaceholderText = self.window.options.SearchPlaceholder or "Search features...",
		ClearTextOnFocus = false,
		TextTruncate = Enum.TextTruncate.None,
		ClipsDescendants = true,
		Parent = box,
		Theme = { PlaceholderColor3 = "TextMuted" },
	})
	self.query = query

	self.cleanup:connect(query.Focused, function()
		Theme.bind(stroke, { Color = "Accent" })
		Animations.tween(stroke, { Transparency = 0.35 }, Theme.Motion.Hover)
	end)
	self.cleanup:connect(query.FocusLost, function(enter)
		Animations.tween(stroke, { Transparency = 1 }, Theme.Motion.Hover)
		if enter then
			local entry = self.results[self.resultIndex]
			if entry then
				entry.activate()
				query.Text = ""
			end
		end
	end)
	self.cleanup:connect(query:GetPropertyChangedSignal("Text"), function()
		self:_filter(query.Text)
	end)
end

function Sidebar:_buildProfile(panel: Frame, options)
	local row = Factory.button({
		Name = "AccountProfile",
		Position = UDim2.fromOffset(INSET, PROFILE_Y),
		Size = UDim2.new(1, -INSET * 2, 0, 48),
		BackgroundTransparency = 0.25,
		Interactable = self.window.account.enabled,
		Selectable = self.window.account.enabled,
		Parent = panel,
		Theme = { BackgroundColor3 = "SurfaceHover" },
	}, {
		Factory.corner("MD"),
		-- Larger identity icon shares the navigation icon center and text column.
		Factory.padding(0, ROW_PADDING, 0, ROW_PADDING - (PROFILE_ICON - ICON) / 2),
		Factory.list(GAP - (PROFILE_ICON - ICON) / 2, true),
	})

	self.profile = row
	row:SetAttribute("Selected", false)
	local avatar = Account.avatar(self.window, PROFILE_ICON, self.cleanup)
	avatar.Name = "Avatar"
	avatar.LayoutOrder = 1
	avatar.Parent = row

	local text = Factory.new("Frame", {
		Name = "ProfileText",
		Size = UDim2.fromOffset(0, 32),
		BackgroundTransparency = 1,
		LayoutOrder = 2,
		Parent = row,
	}, { Factory.fill(), Factory.list(0) })
	self.titleLabel = Factory.text({
		Text = options.Title,
		Typography = "Feature",
		Size = UDim2.new(1, 0, 0, 18),
		LayoutOrder = 1,
		Parent = text,
	})
	self.subtitleLabel = Factory.text({
		Text = options.Subtitle or "",
		Typography = "Description",
		Size = UDim2.new(1, 0, 0, 14),
		LayoutOrder = 2,
		Parent = text,
		Theme = { TextColor3 = "TextMuted" },
	})
	self.cleanup:add(Account.observe(self.window, function(data)
		self.titleLabel.Text, self.subtitleLabel.Text = data.title, data.subtitle
	end))
	self.cleanup:connect(row.Activated, function()
		self.window:SelectPage("account")
	end)
	self.cleanup:connect(row:GetPropertyChangedSignal("GuiState"), function()
		self:_renderProfile()
	end)
end

function Sidebar:_renderProfile()
	local row = self.profile
	local selected = self.selected ~= nil and self.selected.id == "account"
	local pressed = row.GuiState == Enum.GuiState.Press
	row:SetAttribute("Selected", selected)
	Theme.bind(row, { BackgroundColor3 = if pressed then "Border" elseif selected then "SurfaceActive" else "SurfaceHover" })
	Animations.tween(row, { BackgroundTransparency = if selected or pressed then 0 elseif row.GuiState == Enum.GuiState.Hover then 0.05 else 0.25 }, Theme.Motion.Hover)
end

function Sidebar:addPage(page)
	local options = page.options
	local group = options.Group or 1
	local count = #self.rows + 1
	local pinned = options.Footer == true

	local spacer
	local previous
	for i = #self.rows, 1, -1 do
		if not self.rows[i].pinned then
			previous = self.rows[i]
			break
		end
	end
	if not pinned and previous and previous.group ~= group then
		spacer = Factory.new("Frame", {
			Name = "GroupGap",
			Size = UDim2.new(1, 0, 0, 10),
			BackgroundTransparency = 1,
			LayoutOrder = count * 2 - 1,
			Parent = self.list,
		})
	end

	local button = navigationRow(if pinned then self.footerList else self.list, page.id, count * 2)

	local iconSpec = options.Icon or "circle"
	if type(iconSpec) == "string" then
		iconSpec = { Icon = iconSpec, Color = "TextSecondary" }
	end
	local icon = Icons.create(iconSpec, ICON, {
		Size = UDim2.fromOffset(ICON, ICON), LayoutOrder = 1, Parent = button,
	})

	local label = Factory.text({
		Text = options.Title,
		Typography = "Navigation",
		Size = UDim2.new(0, 0, 1, 0),
		LayoutOrder = 2,
		Parent = button,
	}, { Factory.fill() })

	local row = {
		page = page,
		group = group,
		button = button,
		label = label,
		icon = icon,
		spacer = spacer,
		pinned = pinned,
		state = "Idle",
	}
	self:_setBadge(row, options.Badge)

	Interact.watch(button, function(state, animate)
		row.state = state
		self:_paintRow(row, animate)
	end, self.cleanup)
	self.cleanup:connect(button.Activated, function()
		self.window:SelectPage(page.id)
	end)

	table.insert(self.rows, row)
	if pinned then
		self:_layoutRegions()
	end
	return row
end

function Sidebar:_isActive(row): boolean
	local page = self.selected
	if not page then
		return false
	end
	local parentId = page.options.Parent
	return row.page == page or (parentId ~= nil and row.page.id == parentId)
end

-- List rows are filled by the sliding pill when selected; pinned rows carry their own selection fill.
function Sidebar:_paintRow(row, animate: boolean?)
	local active = self:_isActive(row)
	local alpha = 1
	if active then
		alpha = if row.pinned then self.activeAlpha or 0 else 1
	elseif row.state == "Press" then
		alpha = 0.45
	elseif row.state == "Hover" then
		alpha = 0.7
	end
	Animations.tween(row.button, { BackgroundTransparency = alpha }, if animate then Theme.Motion.Hover else nil)
end

-- Sizes the scrolling list around whatever is pinned beneath it.
function Sidebar:_layoutRegions()
	local pinned = 0
	for _, row in self.rows do
		if row.pinned then
			pinned += 1
		end
	end
	local footer = if pinned > 0 then FOOTER_TOP + pinned * ROW + (pinned - 1) else 0
	local reserved = BOTTOM + footer + (if pinned > 0 then 6 else 0)
	self.footer.Visible = pinned > 0
	self.footer.Size = UDim2.new(1, 0, 0, footer)
	self.list.Size = UDim2.new(1, 0, 1, -NAV_Y - reserved)
	if self.pillLayer then
		self.pillLayer.Size = self.list.Size
	end
	self.fadeTop.Position = UDim2.fromOffset(0, NAV_Y)
	self.fadeBottom.Position = UDim2.new(0, 0, 1, -reserved)
end

function Sidebar:_setBadge(row, text: string?)
	if row.badge then
		row.badge:Destroy()
		row.badge = nil
	end
	if text then
		row.badge = Display.badge(text)
		row.badge.Size = UDim2.fromOffset(0, 18)
		row.badge.BackgroundTransparency = 0.25
		Theme.bind(row.badge, { BackgroundColor3 = "SurfaceHover" })
		row.badge:FindFirstChildOfClass("UICorner").CornerRadius = UDim.new(0, 4)
		local padding = row.badge:FindFirstChildOfClass("UIPadding")
		padding.PaddingLeft = UDim.new(0, 5)
		padding.PaddingRight = UDim.new(0, 5)
		row.badge.Label.TextXAlignment = Enum.TextXAlignment.Center
		Factory.new("UISizeConstraint", { MinSize = Vector2.new(22, 18), Parent = row.badge })
		row.badge.LayoutOrder = 3
		row.badge.Parent = row.button
	end
end

function Sidebar:updatePage(page)
	for _, row in self.rows do
		if row.page == page then
			row.label.Text = page.options.Title
			self:_setBadge(row, page.options.Badge)
		end
	end
end

function Sidebar:removePage(page)
	for i, row in self.rows do
		if row.page == page then
			row.button:Destroy()
			if row.spacer then
				row.spacer:Destroy()
			end
			table.remove(self.rows, i)
			if row.pinned then
				self:_layoutRegions()
			end
			break
		end
	end
	task.defer(function()
		self:_placePill(false)
	end)
end

function Sidebar:relayout()
	self:_placePill(false)
end

-- overlay: the narrow layout's drawer, which slides over the page and so frosts almost solid.
function Sidebar:setOverlay(overlay: boolean)
	-- Tracked here, not read back: the property is stored as float32 and never equals the number set.
	if self.overlay == overlay then
		return
	end
	self.overlay = overlay
	self:_paintGlass()
end

-- alpha: the sidebar's own glass (Window:SetGlass); the drawer still frosts almost solid over the page.
function Sidebar:setGlass(alpha: number)
	self.alpha = alpha
	self:_paintGlass()
end

function Sidebar:_paintGlass()
	local alpha = if self.overlay then math.min(self.alpha, Theme.Glass.Drawer) else self.alpha
	self.fill.BackgroundTransparency = alpha
	self.fadeAlpha = alpha
	self.updateScrolling()
end

-- A nested page (options.Parent) highlights its parent's row.
function Sidebar:_selectedRow()
	local target = self.selected
	local parentId = target and target.options.Parent
	for _, row in self.rows do
		if row.page == target or (parentId and row.page.id == parentId) then
			return row
		end
	end
	return nil
end

function Sidebar:_placePill(animate: boolean)
	if self.window.destroyed or not self.Instance.Parent then
		return
	end
	local row = self:_selectedRow()
	local pill = self.pill
	if not row or row.pinned or not row.button.Visible then
		pill.Visible = false
		return
	end
	local scale = self.Instance.AbsoluteSize.X / self.Instance.Size.X.Offset
	if scale <= 0 then
		return
	end
	local offset = (row.button.AbsolutePosition - self.pillLayer.AbsolutePosition) / scale
	pill.Size = UDim2.fromOffset(math.round(row.button.AbsoluteSize.X / scale), ROW)
	local goal = UDim2.fromOffset(math.round(offset.X), math.round(offset.Y))
	if animate and pill.Visible then
		Animations.tween(pill, { Position = goal }, Theme.Motion.Page, Enum.EasingStyle.Quint)
	else
		Animations.tween(pill, { Position = goal })
	end
	pill.Visible = true
end

function Sidebar:select(page)
	self.selected = page
	self:_renderProfile()
	for _, row in self.rows do
		local active = self:_isActive(row)
		self:_paintRow(row, true)
		Interact.recolor(row.label, { TextColor3 = if active then "TextPrimary" else "TextSecondary" }, Theme.Motion.Select)
		if row.icon:IsA("TextLabel") and type(row.page.options.Icon) ~= "table" then
			Interact.recolor(row.icon, { TextColor3 = if active then "TextPrimary" else "TextSecondary" }, Theme.Motion.Select)
		end
	end
	task.defer(function()
		self:_placePill(true)
	end)
end

-- Typing searches pages, cards and controls; results replace the nav list until cleared.
function Sidebar:_filter(text: string)
	for _, result in self.resultRows or {} do
		result:Destroy()
	end
	self.resultRows = {}
	self.results = {}
	self.resultIndex = 0

	local searching = string.gsub(text, "%s", "") ~= ""
	for _, row in self.rows do
		-- Pinned rows sit outside the list that search results replace.
		if not row.pinned then
			row.button.Visible = not searching
		end
		if row.spacer then
			row.spacer.Visible = not searching
		end
	end
	self.noResults.Visible = false
	if not searching then
		task.defer(function()
			self:_placePill(false)
		end)
		return
	end
	self.pill.Visible = false

	self.window:_buildAll()
	local results = self.window.ctx.registry:search(text, 30)
	self.results = results
	self.noResults.Visible = #results == 0

	for i, entry in results do
		local button = navigationRow(self.list, "SearchResult", 1000 + i)
		Icons.create(Icons.spec(entry.icon), ICON, {
			Size = UDim2.fromOffset(ICON, ICON), LayoutOrder = 1, Parent = button,
		})
		local text = Factory.new("Frame", {
			Size = UDim2.fromScale(0, 1),
			BackgroundTransparency = 1,
			LayoutOrder = 2,
			Parent = button,
		}, {
			Factory.fill(),
			Factory.list(0, false, { VerticalAlignment = Enum.VerticalAlignment.Center }),
		})
		Factory.text({ Text = entry.title, Size = UDim2.new(1, 0, 0, 20), Typography = "Feature", Parent = text })
		Factory.text({
			Text = entry.subtitle or "",
			Size = UDim2.new(1, 0, 0, 14),
			Typography = "Hint",
			LayoutOrder = 2,
			Parent = text,
			Theme = { TextColor3 = "TextMuted" },
		})
		button.MouseEnter:Connect(function()
			self:_highlight(i)
		end)
		button.Activated:Connect(function()
			entry.activate()
			self.query.Text = ""
		end)
		self.resultRows[i] = button
	end
	self:_highlight(1)
end

function Sidebar:_highlight(index: number)
	self.resultIndex = index
	for i, row in self.resultRows or {} do
		Animations.tween(row, { BackgroundTransparency = if i == index then 0.3 else 1 }, Theme.Motion.Hover)
	end
end

function Sidebar:moveResult(step: number): boolean
	if not self.query:IsFocused() or #self.results == 0 then
		return false
	end
	self:_highlight(math.clamp(self.resultIndex + step, 1, #self.results))
	return true
end

function Sidebar:setIdentity(title: string?, subtitle: string?)
	-- Keep the legacy setter callable without replacing Roblox account identity.
	local data = Account.presentation(self.window)
	self.titleLabel.Text, self.subtitleLabel.Text = data.title, data.subtitle
end

function Sidebar:Destroy()
	self.cleanup:clean()
end

return Sidebar

end

-- Window/Window
loaders[nodes["Window/Window"]] = function(script, require)
local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")

local Library = script.Parent.Parent
local Core = Library.Core
local Theme = require(Core.Theme)
local Factory = require(Core.Factory)
local Animations = require(Core.Animations)
local Cleanup = require(Core.Cleanup)
local Icons = require(Core.Icons)
local Input = require(Core.Input)
local Interact = require(Core.Interact)
local Shadow = require(Core.Shadow)
local Store = require(Core.Store)
local Registry = require(Core.Registry)
local Util = require(Core.Util)
local Blur = require(Core.Blur)
local PopupManager = require(Library.Overlays.PopupManager)
local Notifications = require(Library.Overlays.Notifications)
local CommandPalette = require(Library.Overlays.CommandPalette)
local Dialog = require(Library.Overlays.Dialog)
local Display = require(Library.Components.Display)
local Sidebar = require(script.Parent.Sidebar)
local Account = require(script.Parent.Account)
local Page = require(script.Parent.Page)
local DragResize = require(script.Parent.DragResize)
local MobileLauncher = require(script.Parent.MobileLauncher)

local HEADER = 48
local MARGIN = 12
local NARROW = 680
local MIN_SCALE = 0.95
-- Touch screens whose short side is at most this are phones: the window adapts its size, not just its scale.
local COMPACT_VIEWPORT = 600
-- Short side (px) at which a phone shows the interface at full size; smaller phones scale down from here.
local COMPACT_REFERENCE = 420
local COMPACT_MIN_SCALE = 0.72
-- Room around the window for its drop shadow; the shadow group clips at its own bounds.
local SHADOW_PAD = 48

local Window = {}
Window.__index = Window

-- The sidebar's glass follows the window's, scaled from their default pairing (Theme.Glass).
local function sidebarAlpha(alpha: number): number
	return math.clamp(Theme.Glass.Sidebar * alpha / Theme.Glass.Window, 0, 0.9)
end

export type Options = {
	Title: string?,
	Subtitle: string?,
	Icon: any?,
	AnimatedIcon: { [string]: any }?,
	Account: Account.Options?,
	Theme: string?,
	Size: UDim2?,
	MinSize: Vector2?,
	ToggleKey: Enum.KeyCode?,
	MaximizeKey: Enum.KeyCode?, -- Ctrl+Shift+key; Unknown disables the recovery shortcut.
	Resizable: boolean?,
	Draggable: boolean?,
	MobileTouchDrag: boolean?,
	MobileToggleButton: boolean?,
	MobileTogglePosition: "Left" | "Right"?,
	Maximizable: boolean?,
	Scale: number?,
	AutoScale: boolean?,
	BlurEnabled: boolean?,
	BlurSize: number?,
	BlurTweenTime: number?,
	Acrylic: boolean?,
	BackgroundTransparency: number?,
	ReducedMotion: boolean?,
	Persistence: Store.Adapter?,
	SearchPlaceholder: string?,
	PalettePreserveQuery: boolean?,
	Parent: Instance?,
	DisplayOrder: number?,
}

function Window.new(options: Options)
	options = Util.merge({
		Subtitle = "Account",
		Resizable = true,
		Draggable = true,
		MobileTouchDrag = true,
		MobileToggleButton = true,
		MobileTogglePosition = "Right",
		Maximizable = true,
		ToggleKey = Enum.KeyCode.RightShift,
		AutoScale = true,
		BlurEnabled = true,
		-- The glass only frosts what the blur softens; a stronger blur keeps text over busy scenes legible.
		BlurSize = 20,
		BlurTweenTime = 0.18,
		Acrylic = true,
		BackgroundTransparency = Theme.Glass.Window,
	}, options)
	local account = Account.resolve(options)
	for _, key in { "MobileTouchDrag", "MobileToggleButton" } do
		assert(type(options[key]) == "boolean", `{key} must be a boolean`)
	end
	assert(options.MobileTogglePosition == "Left" or options.MobileTogglePosition == "Right", "MobileTogglePosition must be Left or Right")
	options.MaximizeKey = options.MaximizeKey or (if options.ToggleKey == Enum.KeyCode.M then Enum.KeyCode.F10 else Enum.KeyCode.M)
	assert(typeof(options.MaximizeKey) == "EnumItem" and options.MaximizeKey.EnumType == Enum.KeyCode, "MaximizeKey must be a KeyCode")
	assert(options.MaximizeKey == Enum.KeyCode.Unknown or (options.MaximizeKey ~= options.ToggleKey and options.MaximizeKey ~= Enum.KeyCode.K), "MaximizeKey conflicts with an existing window shortcut")
	for _, key in { "Scale", "BlurSize", "BlurTweenTime", "BackgroundTransparency" } do
		local value = options[key]
		assert(value == nil or (type(value) == "number" and value == value and math.abs(value) < math.huge), `{key} must be a finite number`)
	end
	options.Scale = math.clamp(options.Scale or 1, 0.6, 1.5)
	options.BackgroundTransparency = math.clamp(options.BackgroundTransparency, 0, 1)

	if options.Theme then
		Theme.set(options.Theme)
	end
	if options.ReducedMotion ~= nil then
		Animations.reducedMotion = options.ReducedMotion
	end

	local requested = options.Size or UDim2.fromOffset(860, 520)
	local self = setmetatable({
		options = options,
		account = account,
		cleanup = Cleanup.new(),
		pages = {},
		pageOrder = {},
		history = {},
		historyIndex = 0,
		size = Vector2.new(requested.X.Offset, requested.Y.Offset),
		minSize = options.MinSize or Vector2.new(720, 440),
		scale = 1,
		visible = false,
		minimized = false,
		maximized = false,
		narrow = false,
		toggleKey = options.ToggleKey,
	}, Window)
	local store = Store.new(options.Persistence)
	Account.initialize(self, store)
	local identity = Account.presentation(self)
	options.Title, options.Subtitle = identity.title, identity.subtitle

	local parent = options.Parent
	if not parent then
		local player = Players.LocalPlayer
		assert(player, "CreateWindow must run on the client (LocalScript) or pass Parent")
		parent = player:WaitForChild("PlayerGui")
	end

	self.gui = self.cleanup:add(Factory.new("ScreenGui", {
		Name = "MacUI",
		ResetOnSpawn = false,
		ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		DisplayOrder = options.DisplayOrder or 50,
		Parent = parent,
	}))
	self.safeArea = Factory.new("Frame", {
		Name = "SafeArea",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Parent = self.gui,
	})

	local registry = Registry.new()
	self.popups = self.cleanup:add(PopupManager.new(self.gui))
	self.notifications = self.cleanup:add(Notifications.new(self.gui))
	self.ctx = {
		store = store,
		registry = registry,
		popups = self.popups,
		-- Sections and tiles frost over an Acrylic window; a solid window keeps them solid too.
		glass = options.Acrylic == true,
		scale = function()
			return self.scale
		end,
		notify = function(n)
			return self:Notify(n)
		end,
		isReserved = function(key)
			if key == self.toggleKey then
				return "the window toggle"
			end
			if key == self.options.MaximizeKey then
				return "the window maximize shortcut"
			end
			return nil
		end,
	}
	self.Flags = store.values

	self:_buildFrame()
	self.palette = self.cleanup:add(CommandPalette.new(self))
	self:_bindInput()

	self.cleanup:connect(self.safeArea:GetPropertyChangedSignal("AbsoluteSize"), function()
		self:_apply(false)
		if self.compact and not self.maximized then
			-- A rotated phone gets a window refitted to the new screen, so put it back in the middle.
			self.position = (self.safeArea.AbsoluteSize - self.size * self.scale) / 2
			self:_apply(false)
		end
	end)
	self.position = Vector2.zero
	self:_apply(false)
	local actual = self.size * self.scale
	self.position = (self.safeArea.AbsoluteSize - actual) / 2
	self:_apply(false)
	self.cleanup:add(function()
		Blur.release(self, 0)
	end)
	if options.MobileToggleButton then
		self.mobileLauncher = self.cleanup:add(MobileLauncher.new(self))
	end
	self:Show()
	if account.enabled then
		self:AddPage({ Id = "account", Title = "Account", Icon = "person", Sidebar = false,
			Keywords = "profile username user", Build = Account.build })
	end
	Account.loadThumbnail(self)

	return self
end

-- The fade group is temporary; the settled window renders directly beside its bounded shadow.
function Window:_buildFrame()
	local options = self.options
	local radius = Theme.get("RadiusWindow")
	local glass = options.Acrylic == true
	local alpha = if glass then options.BackgroundTransparency else 0

	self.root = Factory.new("Frame", {
		Name = "WindowRoot",
		BackgroundTransparency = 1,
		Visible = false,
		Parent = self.safeArea,
	})
	self.uiScale = Factory.new("UIScale", { Parent = self.root })
	self.fade = Factory.new("CanvasGroup", {
		Name = "Fade",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		GroupTransparency = 1,
		ClipsDescendants = true,
		ZIndex = 2,
		Parent = self.root,
	}, { Factory.corner(radius) })

	self.shadow = Factory.new("CanvasGroup", {
		Name = "Shadow",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.new(1, SHADOW_PAD * 2, 1, SHADOW_PAD * 2),
		BackgroundTransparency = 1,
		GroupTransparency = 1,
		Parent = self.root,
	})
	-- The layers hang off a frame matching the window, so the halo follows it through resize and minimize.
	local shadowHost = Factory.new("Frame", {
		Name = "WindowBounds",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.new(1, -SHADOW_PAD * 2, 1, -SHADOW_PAD * 2),
		BackgroundTransparency = 1,
		Parent = self.shadow,
	})
	-- Glass casts an outline halo: as dense along the top edge as the bottom, so a little lighter, and one
	-- layer per pixel of spread so it fades smoothly instead of in visible rings. It stays inside SHADOW_PAD.
	self.cleanup:add(Shadow.new(shadowHost, Util.merge(Shadow.Presets.Large, if glass
		then { Radius = radius, Outline = true, Spread = 40, Layers = 40, Strength = 0.85 }
		else { Radius = radius })))

	self.frame = Factory.new("Frame", {
		Name = "Window",
		Active = true,
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = alpha,
		ClipsDescendants = true,
		ZIndex = 2,
		Parent = self.fade,
		Theme = { BackgroundColor3 = "Background" },
	}, {
		Factory.corner(radius),
		if glass then Factory.rim() else Factory.stroke("Border", 0.15),
	})

	if glass then
		-- Light falling on the glass from the top-left corner.
		Factory.new("Frame", {
			Name = "Sheen",
			Size = UDim2.fromScale(1, 1),
			BackgroundTransparency = Theme.Glass.Sheen,
			Interactable = false,
			ZIndex = 0,
			Parent = self.frame,
			Theme = { BackgroundColor3 = "Sheen" },
		}, {
			Factory.corner(radius),
			Factory.new("UIGradient", {
				Rotation = 45,
				Transparency = NumberSequence.new({
					NumberSequenceKeypoint.new(0, 0),
					NumberSequenceKeypoint.new(0.3, 0.7),
					NumberSequenceKeypoint.new(0.6, 1),
					NumberSequenceKeypoint.new(1, 1),
				}),
			}),
		})
	end

	self.sidebar = self.cleanup:add(Sidebar.new(self, self.frame, {
		Width = 232,
		-- Follows the window's own transparency, so BackgroundTransparency stays the one glass control.
		Transparency = if glass then sidebarAlpha(alpha) else 0,
		Glass = glass,
		Title = options.Title,
		Subtitle = options.Subtitle,
		Icon = options.Icon,
		AnimatedIcon = options.AnimatedIcon,
	}))

	local main = Factory.new("Frame", {
		Name = "Main",
		BackgroundTransparency = 1,
		ClipsDescendants = true,
		Parent = self.frame,
	})
	self.main = main

	local header = Factory.new("Frame", {
		Name = "Header",
		Size = UDim2.new(1, 0, 0, HEADER),
		BackgroundTransparency = 1,
		Active = true,
		Parent = main,
	}, {
		Factory.padding(0, 12),
		Factory.list(8, true, { HorizontalFlex = Enum.UIFlexAlignment.None }),
	})
	self.header = header

	self.menuButton = Display.iconButton("sidebar", 28, function()
		self:_toggleDrawer()
	end)
	self.menuButton.LayoutOrder = 0
	self.menuButton.Visible = false
	self.menuButton.Parent = header

	local nav = Factory.new("Frame", {
		Name = "History",
		Size = UDim2.fromOffset(65, 28),
		BackgroundTransparency = if glass then Theme.Glass.Pane else 0,
		LayoutOrder = 1,
		Parent = header,
		Theme = { BackgroundColor3 = if glass then "Surface" else "Sidebar" },
	}, {
		Factory.corner(14),
		if glass then Factory.rim() else Factory.stroke("Border", 0.35),
	})
	local function navButton(icon: string, x: number)
		local button = Factory.button({
			Position = UDim2.fromOffset(x, 0),
			Size = UDim2.fromOffset(32, 28),
			Parent = nav,
			Theme = { BackgroundColor3 = "ControlHover" },
		}, { Factory.corner(14) })
		Interact.fill(button, {
			Idle = { "ControlHover", 1 },
			Hover = { "ControlHover", 0.35 },
			Press = { "ControlPress", 0 },
			Disabled = { "ControlHover", 1 },
		}, self.cleanup)
		local glyph = Icons.create({ Icon = icon, Color = "TextPrimary" }, 18, {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Parent = button,
		})
		return button, glyph
	end
	local back, backGlyph = navButton("chevron-large-left", 0)
	local forward, forwardGlyph = navButton("chevron-large-right", 33)
	Factory.new("Frame", {
		Position = UDim2.new(0, 32, 0.25, 0),
		Size = UDim2.new(0, 1, 0.5, 0),
		Parent = nav,
		Theme = { BackgroundColor3 = "Border" },
	})
	self.backGlyph, self.forwardGlyph = backGlyph, forwardGlyph
	self.cleanup:connect(back.Activated, function()
		self:Back()
	end)
	self.cleanup:connect(forward.Activated, function()
		self:Forward()
	end)

	local titles = Factory.new("Frame", {
		Name = "HeaderDragRegion",
		Size = UDim2.fromScale(0, 1),
		BackgroundTransparency = 1,
		Active = true,
		LayoutOrder = 2,
		Parent = header,
	}, {
		Factory.fill(),
		Factory.list(10, true),
	})
	self.titleLabel = Factory.text({
		Text = "",
		Typography = "WindowTitle",
		Size = UDim2.fromOffset(0, 24),
		AutomaticSize = Enum.AutomaticSize.X,
		LayoutOrder = 1,
		Parent = titles,
	}, { Factory.new("UIFlexItem", { FlexMode = Enum.UIFlexMode.Shrink }) })
	self.descriptionLabel = Factory.text({
		Text = "",
		Typography = "Description",
		Size = UDim2.new(0, 0, 0, 20),
		LayoutOrder = 2,
		Parent = titles,
		Theme = { TextColor3 = "TextMuted" },
	}, { Factory.fill() })

	self.headerActions = Factory.new("Frame", {
		Size = UDim2.fromScale(0, 1),
		AutomaticSize = Enum.AutomaticSize.X,
		BackgroundTransparency = 1,
		LayoutOrder = 3,
		Parent = header,
	}, { Factory.list(4, true) })

	local searchButton = Display.iconButton("magnifying-glass", 28, function()
		self.palette:open()
	end)
	searchButton.LayoutOrder = 100
	searchButton.Parent = self.headerActions
	self.cleanup:add(Display.tooltip(self.popups, searchButton, "Search everything  (Ctrl+K)"))
	self.optionsButton = Display.iconButton("three-dots-horizontal", 28, function()
		self:_toggleOptions()
	end)
	self.optionsButton.Name = "Options"
	self.optionsButton.LayoutOrder = 101
	self.optionsButton.Parent = self.headerActions

	self.body = Factory.new("Frame", {
		Name = "Body",
		Position = UDim2.fromOffset(0, HEADER),
		Size = UDim2.new(1, 0, 1, -HEADER),
		BackgroundTransparency = 1,
		ClipsDescendants = true,
		Parent = main,
	})

	self.emptyState = Display.empty({
		Icon = "sidebar",
		Title = "No pages yet",
		Hint = "Add a page with Window:AddPage() to get started.",
	})
	self.emptyState.Size = UDim2.fromScale(1, 1)
	self.emptyState.Parent = self.body

	-- Carries an incoming page while it fades in, then hands it back to the body: a CanvasGroup resamples
	-- text, so pages only live in it for the transition. Fading the page itself lets the glass show through;
	-- a veil in the window colour laid over the page would flash darker than the see-through window.
	self.pageFade = Factory.new("CanvasGroup", {
		Name = "PageFade",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		GroupTransparency = 1,
		Visible = false,
		Parent = self.body,
	})

	self.scrim = Factory.button({
		Name = "DrawerScrim",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Visible = false,
		ZIndex = 5,
		Parent = self.frame,
		Theme = { BackgroundColor3 = "Scrim" },
	})
	self.cleanup:connect(self.scrim.Activated, function()
		self:_toggleDrawer(false)
	end)

	self.dragController = DragResize.drag(self)
	if options.Resizable then
		self.grip = DragResize.resize(self, self.frame)
	end
	self:_updateHistoryButtons()
end

function Window:_toggleOptions()
	if self.optionsPopup then self.optionsPopup.close() return end
	local cleanup = Cleanup.new()
	local menu = PopupManager.surface(212, { Name = "WindowOptions" })
	Factory.padding(4).Parent = menu
	local row = Factory.button({ Name = "AutoCensorUser", Size = UDim2.fromOffset(204, 32), Parent = menu,
		Theme = { BackgroundColor3 = "SurfaceHover" } }, { Factory.corner("SM") })
	local check = Icons.create("check", 16, { Position = UDim2.fromOffset(8, 8), Parent = row })
	Factory.text({ Text = "Auto Censor User", Position = UDim2.fromOffset(32, 0),
		Size = UDim2.new(1, -40, 1, 0), Parent = row })
	cleanup:add(self:ObserveAccount(function(data)
		check.Visible = data.censored
		row:SetAttribute("Checked", data.censored)
	end))
	cleanup:connect(row.MouseEnter, function()
		Animations.tween(row, { BackgroundTransparency = 0 }, Theme.Motion.Hover)
	end)
	cleanup:connect(row.MouseLeave, function()
		Animations.tween(row, { BackgroundTransparency = 1 }, Theme.Motion.Hover)
	end)
	cleanup:connect(row.Activated, function()
		self:SetAutoCensorUser(not self:GetAccountPresentation().censored)
	end)
	self.optionsPopup = self.popups:open({ content = menu, anchor = self.optionsButton, align = "right",
		onClose = function()
			self.optionsPopup = nil
			cleanup:clean()
		end })
end

function Window:GetAccountPresentation()
	return Account.presentation(self)
end

-- Immediately delivers current presentation; returns an unsubscribe function.
function Window:ObserveAccount(fn)
	assert(type(fn) == "function", "ObserveAccount requires a callback")
	return Account.observe(self, fn)
end

function Window:SetAutoCensorUser(enabled: boolean)
	assert(type(enabled) == "boolean", "AutoCensorUser must be a boolean")
	self.ctx.store:set("AutoCensorUser", enabled)
end

function Window:_bindInput()
	self.cleanup:add(Input.listen(function(input, processed)
		local key = input.KeyCode
		if key == self.toggleKey and not processed and self.toggleKey ~= Enum.KeyCode.Unknown then
			self:Toggle()
			return true
		end
		if not self.visible then
			return false
		end
		if self.options.Maximizable and key == self.options.MaximizeKey and key ~= Enum.KeyCode.Unknown
			and not processed and not UserInputService:GetFocusedTextBox() and Input.ctrlDown()
			and (UserInputService:IsKeyDown(Enum.KeyCode.LeftShift) or UserInputService:IsKeyDown(Enum.KeyCode.RightShift)) then
			self:ToggleMaximize()
			return true
		end
		if self.palette:handleInput(input) then
			return true
		end
		if key == Enum.KeyCode.K and Input.ctrlDown() then
			self.palette:toggle()
			return true
		end
		if key == Enum.KeyCode.Down and self.sidebar:moveResult(1) then
			return true
		end
		if key == Enum.KeyCode.Up and self.sidebar:moveResult(-1) then
			return true
		end
		return false
	end))
	self.cleanup:add(function()
		if self.stopDrag then
			self.stopDrag()
		end
	end)
end

function Window:_fitScale(vp: Vector2): number
	if not self.options.AutoScale then
		return self.options.Scale
	end
	if UserInputService.TouchEnabled and math.min(vp.X, vp.Y) <= COMPACT_VIEWPORT then
		-- Phones keep text and touch targets readable: the scale follows the short side of the screen
		-- only, and the window gives up size to fit (see _apply) instead of shrinking its contents.
		-- It never depends on the window's own size, so free resize cannot cancel itself.
		return math.min(self.options.Scale, math.clamp(math.min(vp.X, vp.Y) / COMPACT_REFERENCE, COMPACT_MIN_SCALE, 1))
	end
	local fit = math.min((vp.X - MARGIN * 2) / self.minSize.X, (vp.Y - MARGIN * 2) / self.minSize.Y)
	return math.min(self.options.Scale, math.max(MIN_SCALE, fit))
end

function Window:_apply(animate: boolean?)
	if self.destroyed then return end
	local vp = self.safeArea.AbsoluteSize
	if vp.X <= MARGIN * 2 or vp.Y <= MARGIN * 2 then
		return
	end
	local scale = self:_fitScale(vp)
	self.scale = scale
	local room = Vector2.new(math.floor((vp.X - MARGIN * 2) / scale), math.floor((vp.Y - MARGIN * 2) / scale))
	self.compact = self.options.AutoScale == true and UserInputService.TouchEnabled == true
		and math.min(vp.X, vp.Y) <= COMPACT_VIEWPORT

	if self.maximized then
		self.size = room
		self.position = Vector2.new(MARGIN, MARGIN)
	else
		local width, height = math.max(self.size.X, self.minSize.X), math.max(self.size.Y, self.minSize.Y)
		if self.compact then
			-- A phone window is never larger than the screen, even where that is below the desktop minimum.
			width, height = math.min(width, room.X), math.min(height, room.Y)
		end
		self.size = Vector2.new(math.round(width), math.round(height))
	end

	local height = if self.minimized then HEADER else self.size.Y
	local motion = if animate then Theme.Motion.Minimize else nil

	Animations.tween(self.uiScale, { Scale = scale })
	Animations.tween(self.root, { Position = UDim2.fromOffset(math.round(self.position.X), math.round(self.position.Y)) }, motion)
	local target = UDim2.fromOffset(math.round(self.size.X), math.round(height))
	Animations.tween(self.root, { Size = target }, motion)

	local narrow = self.size.X < NARROW
	local sidebarWidth = if narrow then math.min(232, self.size.X) else math.clamp(math.round(self.size.X * 0.27), 220, 240)
	self.sidebarWidth = sidebarWidth
	self.sidebar.Instance.Size = UDim2.new(0, sidebarWidth, 1, 0)
	if narrow ~= self.narrow then
		self.narrow = narrow
		self.drawerOpen = false
	end
	self:_layoutDrawer()
	self.sidebar:relayout()

	self.popups:setScale(scale)
	self.notifications:setScale(scale)
	if self.grip then
		self.grip.Visible = self.options.Resizable and not self.minimized and not self.maximized
	end
end

function Window:_layoutDrawer()
	local sidebar = self.sidebar.Instance
	local controls = self.sidebar.windowControls
	local controlsParent = if self.narrow then self.header else sidebar
	if controls.Parent ~= controlsParent then
		controls.Parent = controlsParent
		controls.LayoutOrder = -1
		controls.Position = UDim2.fromOffset(16, 15)
	end
	self.menuButton.Visible = self.narrow
	self.sidebar:setOverlay(self.narrow)
	if self.narrow then
		self.main.Position = UDim2.new()
		self.main.Size = UDim2.fromScale(1, 1)
		sidebar.ZIndex = 6
		self.scrim.Visible = self.drawerOpen == true
		Animations.tween(self.scrim, { BackgroundTransparency = if self.drawerOpen then 0.5 else 1 }, Theme.Motion.Select)
		Animations.tween(sidebar, {
			Position = UDim2.fromOffset(if self.drawerOpen then 0 else -self.sidebarWidth - 2, 0),
		}, Theme.Motion.Expand)
	else
		self.scrim.Visible = false
		sidebar.ZIndex = 1
		sidebar.Position = UDim2.new()
		self.main.Position = UDim2.fromOffset(self.sidebarWidth, 0)
		self.main.Size = UDim2.new(1, -self.sidebarWidth, 1, 0)
	end
end

function Window:_toggleDrawer(open: boolean?)
	if not self.narrow then
		return
	end
	if open == nil then
		open = not self.drawerOpen
	end
	self.drawerOpen = open
	self:_layoutDrawer()
end

-- Pages

function Window:AddPage(options: Page.Options)
	assert(type(options) == "table" and options.Title, "AddPage needs a Title")
	local id = options.Id or string.lower(options.Title)
	assert(self.pages[id] == nil, `Page id "{id}" already exists`)
	local page = Page.new(self, options)
	self.pages[page.id] = page
	table.insert(self.pageOrder, page)
	if options.Sidebar ~= false then self.sidebar:addPage(page) end
	if not self.current and options.Sidebar ~= false then
		self:SelectPage(page.id)
	end
	return page
end

function Window:GetPage(id: string)
	return self.pages[id]
end

function Window:_pageChanged(page)
	self.sidebar:updatePage(page)
	if self.current == page then
		self.titleLabel.Text = page.options.Title
	end
end

function Window:_removePage(page)
	self.pages[page.id] = nil
	local index = table.find(self.pageOrder, page)
	if index then
		table.remove(self.pageOrder, index)
	end
	self.sidebar:removePage(page)
	for i = #self.history, 1, -1 do
		if self.history[i] == page.id then
			table.remove(self.history, i)
			if self.historyIndex >= i then
				self.historyIndex -= 1
			end
		end
	end
	if self.current == page then
		self.current = nil
		local first = self.pageOrder[1]
		if first then
			self:SelectPage(first.id, true)
		else
			self.titleLabel.Text = ""
			self.emptyState.Visible = true
		end
	end
	self:_updateHistoryButtons()
end

function Window:_buildAll()
	for _, page in self.pageOrder do
		page:EnsureBuilt()
	end
end

function Window:SelectPage(id: string, skipHistory: boolean?)
	local page = self.pages[id]
	if not page then
		warn(`[MacUI] no page "{id}"`)
		return
	end
	if self.current ~= page then
		self.emptyState.Visible = false
		if self.current then
			self.current:_show(false)
		end
		self.current = page
		page:_show(true)
		self:_revealPage(page)
		self.titleLabel.Text = page.options.Title
		self.descriptionLabel.Text = page.options.Description or ""
		for _, label in { self.titleLabel, self.descriptionLabel } do
			Animations.tween(label, { TextTransparency = if Animations.reducedMotion then 0 else 1 })
			Animations.tween(label, { TextTransparency = 0 }, Theme.Motion.Page)
		end
		self.sidebar:select(page)
		self.popups:closeAll()

		if not skipHistory then
			for i = #self.history, self.historyIndex + 1, -1 do
				self.history[i] = nil
			end
			table.insert(self.history, id)
			if #self.history > 50 then
				table.remove(self.history, 1)
			end
			self.historyIndex = #self.history
		end
		self:_updateHistoryButtons()
	end
	if self.narrow then
		self:_toggleDrawer(false)
	end
end

-- Fades the incoming page in from transparent, inside the temporary page fade group.
function Window:_revealPage(page)
	local group = self.pageFade
	if not group then
		return
	end
	local previous = self.fadingPage
	if previous then
		-- A page switch mid-fade hands the earlier page back before the next one takes the group.
		self.fadingPage = nil
		if previous.scroller.Parent == group then
			previous.scroller.Parent = self.body
		end
	end
	-- While the window itself fades in, its fade already reveals the page; skip a nested group then.
	if Animations.reducedMotion or not self.visible or self.frame.Parent ~= self.root then
		group.Visible = false
		return
	end
	self.fadingPage = page
	page.scroller.Parent = group
	group.Visible = true
	Animations.tween(group, { GroupTransparency = 1 })
	local tween = Animations.tween(group, { GroupTransparency = 0 }, Theme.Motion.Page, Enum.EasingStyle.Quad)
	local function finish()
		if self.fadingPage ~= page then
			return
		end
		self.fadingPage = nil
		if page.scroller.Parent == group then
			page.scroller.Parent = self.body
		end
		group.Visible = false
	end
	if tween then
		tween.Completed:Once(function(state)
			if state == Enum.PlaybackState.Completed then
				finish()
			end
		end)
	else
		finish()
	end
end

function Window:_updateHistoryButtons()
	Theme.bind(self.backGlyph, { TextColor3 = if self.historyIndex > 1 then "TextPrimary" else "TextMuted" })
	Theme.bind(self.forwardGlyph, { TextColor3 = if self.historyIndex < #self.history then "TextPrimary" else "TextMuted" })
end

function Window:Back()
	if self.historyIndex > 1 then
		self.historyIndex -= 1
		self:SelectPage(self.history[self.historyIndex], true)
	end
end

function Window:Forward()
	if self.historyIndex < #self.history then
		self.historyIndex += 1
		self:SelectPage(self.history[self.historyIndex], true)
	end
end

-- Visibility

function Window:_syncLoadingAnimations()
	for _, page in self.pageOrder do
		for _, section in page.sections do
			for _, card in section.cards do
				if card.spinner.Visible then card:SetLoading(true) end
			end
		end
	end
end

function Window:_setBlur(visible: boolean)
	if visible and self.options.BlurEnabled then
		Blur.set(self, self.options.BlurSize, self.options.BlurTweenTime)
	else
		Blur.release(self, self.options.BlurTweenTime)
	end
end

function Window:Show()
	if self.destroyed or self.visible then
		return
	end
	self.visible = true
	self:_syncLoadingAnimations()
	if self.mobileLauncher then self.mobileLauncher:refresh() end
	self.root.Visible = true
	self:_apply(false)
	self.frame.Parent = self.fade
	-- The window rises a few pixels as it fades in, and sinks as it leaves.
	Animations.tween(self.fade, { Position = UDim2.fromOffset(0, if Animations.reducedMotion then 0 else 10) })
	Animations.tween(self.fade, { Position = UDim2.fromOffset(0, 0) }, Theme.Motion.Popup)
	local tween = Animations.tween(self.fade, { GroupTransparency = 0 }, Theme.Motion.Popup)
	-- Render text directly once the fade ends; persistent CanvasGroups resample glyphs.
	local function finish()
		if not self.destroyed and self.visible then
			self.frame.Parent = self.root
		end
	end
	if tween then
		tween.Completed:Once(function(state)
			if state == Enum.PlaybackState.Completed then
				finish()
			end
		end)
	else
		finish()
	end
	Animations.tween(self.shadow, { GroupTransparency = 0 }, Theme.Motion.Popup)
	self:_setBlur(true)
end

function Window:Hide()
	if self.destroyed or not self.visible then
		return
	end
	self.visible = false
	self:_syncLoadingAnimations()
	if self.mobileLauncher then self.mobileLauncher:refresh() end
	if self.stopDrag then self.stopDrag() end
	self.popups:closeAll()
	self:_setBlur(false)
	self.frame.Parent = self.fade
	Animations.tween(self.fade, { Position = UDim2.fromOffset(0, 8) }, Theme.Motion.Popup)
	local tween = Animations.tween(self.fade, { GroupTransparency = 1 }, Theme.Motion.Popup)
	Animations.tween(self.shadow, { GroupTransparency = 1 }, Theme.Motion.Popup)
	local function finish()
		if not self.destroyed and not self.visible then
			self.root.Visible = false
		end
	end
	if tween then
		tween.Completed:Once(function(state)
			if state == Enum.PlaybackState.Completed then
				finish()
			end
		end)
	else
		finish()
	end
end

function Window:Toggle()
	if self.visible then
		self:Hide()
	else
		self:Show()
	end
end

function Window:IsVisible(): boolean
	return self.visible
end

function Window:SetMinimized(minimized: boolean)
	assert(type(minimized) == "boolean", "SetMinimized needs a boolean")
	if self.destroyed or self.minimized == minimized then return end
	if self.stopDrag then self.stopDrag() end
	self.minimized = minimized
	self.popups:closeAll()
	self:_apply(true)
end

function Window:SetMaximized(maximized: boolean)
	assert(type(maximized) == "boolean", "SetMaximized needs a boolean")
	if self.destroyed or (self.maximized == maximized and not self.minimized) then return end
	if self.stopDrag then self.stopDrag() end
	if maximized and not self.maximized then
		self.restore = { size = self.size, position = self.position }
	elseif not maximized and self.maximized and self.restore then
		self.size, self.position = self.restore.size, self.restore.position
	end
	self.maximized = maximized
	self.minimized = false
	self:_apply(true)
end

function Window:Maximize()
	self:SetMaximized(true)
end

function Window:Restore()
	self:SetMaximized(false)
end

function Window:ToggleMaximize()
	self:SetMaximized(not self.maximized)
end

function Window:SetToggleKey(key: Enum.KeyCode)
	self.toggleKey = key
end

function Window:SetTitle(title: string?, subtitle: string?)
	self.sidebar:setIdentity(title, subtitle)
end

function Window:SetTheme(name: string)
	Theme.set(name)
end

function Window:SetReducedMotion(reduced: boolean)
	Animations.reducedMotion = reduced
end

-- Acrylic windows: how much of the blurred game shows through the window and its sidebar (0 solid, 1 clear).
-- A solid window (Acrylic = false) keeps the value for later but stays opaque.
function Window:SetGlass(transparency: number)
	assert(type(transparency) == "number" and transparency == transparency and math.abs(transparency) < math.huge, "Glass transparency must be a finite number")
	local alpha = math.clamp(transparency, 0, 1)
	self.options.BackgroundTransparency = alpha
	if self.destroyed or not self.options.Acrylic then
		return
	end
	self.frame.BackgroundTransparency = alpha
	self.sidebar:setGlass(sidebarAlpha(alpha))
end

-- Strength of the world blur behind the window while it is shown; 0 turns the blur off.
function Window:SetBlurSize(size: number)
	assert(type(size) == "number" and size == size and math.abs(size) < math.huge, "BlurSize must be a finite number")
	self.options.BlurSize = math.clamp(size, 0, 56)
	if self.visible and not self.destroyed then
		self:_setBlur(true)
	end
end

-- Accent for every window and theme this session; nil restores each theme's own (same as MacUI:SetAccent).
function Window:SetAccent(color: Color3?)
	Theme.setAccent(color)
end

function Window:SetScale(scale: number)
	assert(type(scale) == "number" and scale == scale and math.abs(scale) < math.huge, "Scale must be a finite number")
	self.options.Scale = math.clamp(scale, 0.6, 1.5)
	self:_apply(false)
end

-- Overlays

function Window:Notify(options: Notifications.Options)
	return self.notifications:notify(options)
end

function Window:Confirm(options: Dialog.Options)
	return Dialog.confirm(self.popups, self.frame, options)
end

function Window:OpenCommandPalette(query: string?)
	self.palette:open(query)
end

function Window:AddHeaderAction(options: { Icon: string, Tooltip: string?, Callback: () -> () })
	local button = Display.iconButton(options.Icon, 30, options.Callback)
	button.Parent = self.headerActions
	if options.Tooltip then
		self.cleanup:add(Display.tooltip(self.popups, button, options.Tooltip))
	end
	return button
end

-- State

function Window:GetFlag(id: string): any
	return self.ctx.store:get(id)
end

function Window:SetFlag(id: string, value: any)
	if id == "AutoCensorUser" then assert(type(value) == "boolean", "AutoCensorUser must be a boolean") end
	self.ctx.store:set(id, value)
end

function Window:OnFlagChanged(id: string, fn: (any, any) -> ()): () -> ()
	return self.ctx.store:observe(id, fn)
end

function Window:ExportConfig(): { [string]: any }
	return self.ctx.store:snapshot()
end

function Window:ImportConfig(data: { [string]: any })
	local store = self.ctx.store
	for id, raw in data do
		local current = store:get(id)
		local value = Store.decode(raw)
		if current ~= nil and typeof(value) == typeof(current) then
			store:set(id, value)
		end
	end
end

function Window:Destroy()
	if self.destroyed then
		return
	end
	self.destroyed = true
	for i = #self.pageOrder, 1, -1 do
		local page = self.pageOrder[i]
		for j = #page.sections, 1, -1 do
			page.sections[j]:Destroy()
		end
		page.cleanup:clean()
	end
	table.clear(self.pages)
	table.clear(self.pageOrder)
	self.cleanup:clean()
end

return Window

end

-- init
loaders[nodes[""]] = function(script, require)
local Theme = require(script.Core.Theme)
local Animations = require(script.Core.Animations)
local Icons = require(script.Core.Icons)
local Window = require(script.Window.Window)
local AnimatedImage = require(script.Components.AnimatedImage)

local MacUI = {
	Name = "MacUI",
	Version = "1.0.0",
	Theme = Theme,
	Icons = Icons,
	AnimatedImage = AnimatedImage,
	UpdateLogs = require(script.Data.UpdateLogs),
}

function MacUI:CreateWindow(options: Window.Options?)
	return Window.new(options or {})
end

function MacUI:SetTheme(name: string)
	Theme.set(name)
end

function MacUI:RegisterTheme(name: string, tokens: { [string]: any })
	Theme.register(name, tokens)
end

function MacUI:SetReducedMotion(reduced: boolean)
	Animations.reducedMotion = reduced
end

-- One accent colour across every theme this session; nil restores each theme's own.
function MacUI:SetAccent(color: Color3?)
	Theme.setAccent(color)
end

return MacUI

end
local function load(module)
    if cache[module] ~= nil then return cache[module] end
    assert(loaders[module], "MacUI: unknown module")
    assert(not loading[module], "MacUI: circular module dependency")
    loading[module] = true
    local ok, value = pcall(loaders[module], module, load)
    loading[module] = nil
    if not ok then error("MacUI / " .. module.Name .. ": " .. tostring(value), 2) end
    cache[module] = value
    return value
end
local MacUI = load(nodes[""])
local createWindow = MacUI.CreateWindow
function MacUI:CreateWindow(options)
    options = table.clone(options or {})
    if not options.Parent and type(gethui) == "function" then
        local ok, parent = pcall(gethui)
        if ok and typeof(parent) == "Instance" then options.Parent = parent end
    end
    return createWindow(self, options)
end
return MacUI

end)()

-- Demo only: AutoPlayDemo=false disables sample inventory; injected catalogs/providers take precedence.
return function(parent: Instance?, demoOptions: { [string]: any }?)
	demoOptions = demoOptions or {}

	local player = Players.LocalPlayer

	local Window = UI:CreateWindow({
		Subtitle = "Account",
		Size = UDim2.fromOffset(860, 520),
		ToggleKey = Enum.KeyCode.RightShift,
		Resizable = true,
		Draggable = true,
		Parent = parent,
	})

	-- Dashboard

	local Dashboard = Window:AddPage({
		Id = "dashboard",
		Title = "Dashboard",
		Description = "Session overview",
		Icon = "four-squares-grid",
	})

	local Session = Dashboard:AddSection({ Title = "Session" })

	local identity = Window:GetAccountPresentation()
	local profile = Session:AddCard({
		Id = "session-status",
		Title = identity.displayName,
		Description = identity.sessionDescription,
		Icon = "person",
		NavigateTo = "account",
	})
	profile.cleanup:add(Window:ObserveAccount(function(data)
		profile:SetTitle(data.displayName)
		profile:SetDescription(data.sessionDescription)
	end))

	local Uptime = Session:AddCard({ Title = "Session time", Description = "Time since this window opened", Icon = "clock" })
	local uptimeLabel = Uptime:AddLabel({ Title = "Elapsed", Value = "0s" })
	local fpsLabel = Uptime:AddLabel({ Title = "Frame rate", Value = "-" })
	local started = os.clock()
	task.spawn(function()
		while Window and not Window.destroyed do
			local seconds = math.floor(os.clock() - started)
			uptimeLabel:SetValue(string.format("%dm %02ds", seconds // 60, seconds % 60))
			task.wait(1)
		end
	end)
	local frames, last = 0, os.clock()
	Window.cleanup:connect(RunService.Heartbeat, function()
		frames += 1
		local now = os.clock()
		if now - last >= 1 then
			fpsLabel:SetValue(`{frames} fps`)
			frames, last = 0, now
		end
	end)

	local Activity = Session:AddCard({ Title = "Activity", Description = "Features turned on right now", Icon = "chart-line" })
	local activeStatus = Activity:AddStatus({ Title = "Enabled features", Value = "0 on", Kind = "Neutral" })
	local tracked = {}
	local function refreshActivity()
		local on = 0
		for _, card in tracked do
			if card:GetEnabled() then
				on += 1
			end
		end
		activeStatus:SetValue(`{on} on`, if on > 0 then "Success" else "Neutral")
	end

	local Quick = Dashboard:AddSection({ Title = "Quick actions", Layout = "Grid" })
	local quickActions = {
		{ "Auto Farm", "Jump to farming settings", "two-arrows-loop-clockwise", "automation", "auto-farm" },
		{ "Walk Speed", "Tune movement speed", "person-running", "movement", "walk-speed" },
		{ "Highlights", "Outline players and items", "eye", "visuals", "highlights" },
		{ "Theme", "Switch light or dark", "paint-brush", "settings", "appearance" },
		{ "Shortcuts", "Change window keys", "keyboard", "settings", "shortcuts" },
		{ "Notifications", "Preview toast styles", "bell", "misc", "toasts" },
	}
	for _, info in quickActions do
		local tile = Quick:AddCard({ Title = info[1], Description = info[2], Icon = info[3], Searchable = false })
		tile:AddParagraph({ Content = "Opens the full settings for this feature." })
		tile:AddButton({
			Title = "Open",
			Variant = "Primary",
			Callback = function()
				local page = Window:GetPage(info[4])
				page:EnsureBuilt()
				for _, section in page:GetSections() do
					for _, card in section:GetCards() do
						if card.options.Id == info[5] then
							card:Focus()
							return
						end
					end
				end
			end,
		})
	end

	local Updates = Dashboard:AddSection({}):AddUpdateLog({
		Id = "feature-updates", Title = "Update Logs", InitialVisibleCount = 5,
	})
	UI.UpdateLogs(Updates:GetWriters())

	-- General

	local General = Window:AddPage({ Id = "general", Title = "General", Icon = "gear" })

	local Behaviour = General:AddSection({ Title = "Behaviour" })
	Behaviour:AddCard({
		Id = "open-on-join",
		Title = "Open on join",
		Description = "Show this window when you join the game.",
		Toggle = true,
		Default = true,
	})
	Behaviour:AddCard({
		Id = "remember-page",
		Title = "Remember last page",
		Description = "Reopen the page you used last time.",
		Toggle = true,
		Default = true,
	})
	Behaviour:AddCard({
		Id = "confirm-reset",
		Title = "Confirm before reset",
		Description = "Ask before restoring settings to their defaults.",
		Toggle = true,
		Default = true,
	})
	Behaviour:AddPrioritySelector({
		Id = "task-priority", Title = "Task Order", Columns = 2,
		Items = {
			{ Id = "gather", Label = "Gather" },
			{ Id = "craft", Label = "Craft" },
			{ Id = "deliver", Label = "Deliver" },
		},
	})
	-- Untitled section: the group's own header already says "Filters".
	local Filters = General:AddSection({}):AddToggleDropdownGroup({
		Id = "sample-filters", Title = "Filters", DefaultEnabled = true,
		DefaultExpanded = false, Columns = 3, Responsive = true,
	})
	Filters:AddDropdown({ Id = "sample-region", Title = "Region", Options = { "North", "South", "West" }, Default = "North" })
	Filters:AddDropdown({ Id = "sample-mode", Title = "Mode", Options = { "Fast", "Normal", "Safe" }, Default = "Normal" })
	Filters:AddDropdown({ Id = "sample-quality", Title = "Quality", Options = { "Low", "Medium", "High" }, Default = "High" })

	local Collect = General:AddSection({ Title = "Collection" })
	local autoCollect = Collect:AddCard({
		Id = "auto-collect",
		Title = "Auto Collect",
		Description = "Pick up drops near your character.",
		Icon = "backpack",
		Toggle = true,
		Collapsible = true,
	})
	autoCollect:AddSlider({ Id = "collect-radius", Title = "Radius", Min = 4, Max = 60, Default = 20, Suffix = " studs" })
	autoCollect:AddDropdown({
		Id = "collect-filter",
		Title = "Item types",
		Options = { "Coins", "Gems", "Chests", "Keys", "Consumables" },
		Default = { "Coins", "Gems" },
		Multi = true,
	})
	table.insert(tracked, autoCollect)

	-- Automation

	local Automation = Window:AddPage({ Id = "automation", Title = "Automation", Icon = "two-arrows-loop-clockwise" })

	local Farm = Automation:AddSection({ Title = "Farming", Description = "Configure automated behaviours." })
	local FarmCard = Farm:AddCard({
		Id = "auto-farm",
		Title = "Auto Farm",
		Description = "Move between targets and collect rewards automatically.",
		Icon = "wheat",
		Toggle = true,
		Collapsible = true,
		DefaultExpanded = true,
		Callback = function(on)
			Window:Notify({ Title = if on then "Auto Farm on" else "Auto Farm off", Duration = 2, Kind = if on then "success" else "info" })
		end,
	})
	FarmCard:AddSlider({ Id = "farm-range", Title = "Farm range", Min = 5, Max = 100, Default = 50, Step = 1, Suffix = " studs" })
	FarmCard:AddDropdown({
		Id = "target-mode",
		Title = "Target mode",
		Options = { "Nearest", "Lowest HP", "Highest HP", "Most valuable" },
		Default = "Nearest",
		Searchable = true,
	})
	FarmCard:AddSlider({ Id = "farm-delay", Title = "Delay between targets", Min = 0, Max = 2, Step = 0.05, Default = 0.25, Suffix = "s" })
	FarmCard:AddStepper({ Id = "farm-targets", Title = "Targets at once", Min = 1, Max = 5, Default = 1 })
	FarmCard:AddButton({
		Title = "Reset configuration",
		Variant = "Destructive",
		Callback = function()
			Window:Confirm({
				Title = "Reset Auto Farm?",
				Content = "Range, target mode, delay and target count go back to their defaults.",
				ConfirmText = "Reset",
				Destructive = true,
				OnConfirm = function()
					Window:SetFlag("farm-range", 50)
					Window:SetFlag("target-mode", "Nearest")
					Window:SetFlag("farm-delay", 0.25)
					Window:SetFlag("farm-targets", 1)
					Window:Notify({ Title = "Auto Farm reset", Kind = "success", Duration = 2 })
				end,
			})
		end,
	})
	table.insert(tracked, FarmCard)

	local Quest = Farm:AddCard({
		Id = "auto-quest",
		Title = "Auto Quest",
		Description = "Accept and turn in quests from nearby NPCs.",
		Icon = "book-open",
		Toggle = true,
		Collapsible = true,
	})
	Quest:AddDropdown({ Id = "quest-priority", Title = "Priority", Options = { "Daily first", "Highest reward", "Closest" } })
	Quest:AddToggle({ Id = "quest-skip-dialog", Title = "Skip dialogue", Default = true })
	local questProgress = Quest:AddProgress({ Title = "Current quest" })
	table.insert(tracked, Quest)

	local Rooms = { "Rare chest", "Treasure chest", "Hoard", "Shop", "Shrine", "Curse", "Boss", "Open chests" }
	local RoomPriority = Farm:AddCard({
		Id = "room-priority",
		Title = "Room Priority",
		Description = "Configure room priority order",
		Toggle = true, Default = true, Collapsible = true,
		DefaultExpanded = true,
	})
	-- Keep the demo's existing per-slot string flags; the reusable selector only stores stable IDs.
	local roomIds = { "rare", "treasure", "hoard", "shop", "shrine", "curse", "boss", "open-chests" }
	local roomItems, roomIdByLabel, roomLabelById = {}, {}, {}
	local hasLegacyOrder = false
	for index, label in Rooms do
		local id = roomIds[index]
		roomItems[index] = { Id = id, Label = label }
		roomIdByLabel[label], roomLabelById[id] = id, label
		local flag = Window.ctx.store:define(`priority-{index}`, label)
		hasLegacyOrder = hasLegacyOrder or Window.ctx.store.saved[flag] ~= nil
		Window.cleanup:add(function() Window.ctx.store:remove(flag) end)
	end
	local function legacyOrder()
		local order, seen = {}, {}
		for index = 1, #Rooms do
			local id = roomIdByLabel[Window:GetFlag(`priority-{index}`)]
			if id and not seen[id] then seen[id] = true; table.insert(order, id) end
		end
		for _, id in roomIds do if not seen[id] then table.insert(order, id) end end
		return order
	end
	local syncingLegacy = false
	local function writeLegacy(order)
		syncingLegacy = true
		for index, id in order do Window:SetFlag(`priority-{index}`, roomLabelById[id]) end
		syncingLegacy = false
	end
	local roomSelector = RoomPriority:AddPrioritySelector({
		Id = "room-priority-order", Items = roomItems, Default = legacyOrder(), Columns = "Auto",
		OnChanged = writeLegacy,
	})
	if hasLegacyOrder then roomSelector:SetOrder(legacyOrder(), { Silent = true }) end
	writeLegacy(roomSelector:GetOrder())
	local syncPending = false
	for index = 1, #Rooms do
		Window.cleanup:add(Window:OnFlagChanged(`priority-{index}`, function()
			if syncingLegacy or syncPending then return end
			syncPending = true
			task.defer(function()
				syncPending = false
				if not Window.destroyed then roomSelector:SetOrder(legacyOrder()) end
			end)
		end))
	end
	table.insert(tracked, RoomPriority)

	local Scan = Automation:AddSection({ Title = "Server" })
	local Scanner = Scan:AddCard({
		Id = "server-scan",
		Title = "Server scan",
		Description = "Look for rare spawns on this server.",
		Icon = "binoculars",
		Collapsible = true,
	})
	local scanStatus = Scanner:AddStatus({ Title = "Status", Value = "Idle" })
	local scanProgress = Scanner:AddProgress({ Title = "Progress", Value = 0 })
	Scanner:AddButton({
		Title = "Start scan",
		Variant = "Primary",
		Callback = function()
			Scanner:SetLoading(true)
			scanStatus:SetValue("Scanning", "Accent")
			for i = 1, 20 do
				scanProgress:SetValue(i / 20)
				questProgress:SetValue(i / 20)
				task.wait(0.08)
			end
			Scanner:SetLoading(false)
			scanStatus:SetValue("Done", "Success")
			Window:Notify({ Title = "Scan complete", Content = "No rare spawns found on this server.", Kind = "success" })
		end,
	})

	local Routines = Automation:AddSection({ Title = "Routines", Description = "Small helpers that run in the background." })
	local routineNames = {
		{ "Auto Rejoin", "Rejoin automatically if you get disconnected.", "arrow-rotate-right" },
		{ "Anti AFK", "Stop the idle kick after 20 minutes.", "clock" },
		{ "Auto Sell", "Sell inventory when it is full.", "wallet" },
		{ "Auto Equip Best", "Equip your strongest tool after each upgrade.", "trophy" },
		{ "Auto Claim Rewards", "Claim daily and playtime rewards.", "gift-box" },
		{ "Auto Rebirth", "Rebirth as soon as you meet the requirement.", "arrow-spin-clockwise" },
	}
	for i, info in routineNames do
		local card = Routines:AddCard({
			Id = `routine-{i}`,
			Title = info[1],
			Description = info[2],
			Icon = info[3],
			Toggle = true,
		})
		table.insert(tracked, card)
	end

	-- Auto Play is a peer page; the host owns its sidebar entry, title and navigation history.
	local mockAutoPlay = demoOptions.AutoPlayDemo ~= false and demoOptions.UnitCatalog == nil and demoOptions.CatalogProvider == nil
	local autoPlayOptions = {
		Id = "auto-play", UnitCatalog = demoOptions.UnitCatalog or {}, CatalogProvider = demoOptions.CatalogProvider,
		Preview = mockAutoPlay,
	}
	if mockAutoPlay then
		-- Explicit preview fixtures, never live inventory. Real unit image IDs must come from the game.
		autoPlayOptions.UnitCatalog = {
			{ UnitId = "demo_siren", Name = "Siren (demo)", Rarity = "Mythic", MaxPlace = 3,
				Variants = { { VariantId = "harpy", Name = "Harpy (demo)" } } },
			{ UnitId = "demo_elf", Name = "Elf Mage (demo)", Rarity = "Legendary", MaxPlace = 4 },
			{ UnitId = "demo_bulby", Name = "Bulby (demo)", Rarity = "Epic", MaxPlace = 5 },
			{ UnitId = "demo_guard", Name = "Vanguard (demo)", Rarity = "Rare", MaxPlace = 4 },
		}
		autoPlayOptions.Default = {
			{ StepId = "demo_1", UnitId = "demo_siren", Action = "Place", Count = 1, TargetSlot = "1", Condition = "Wave 1" },
			{ StepId = "demo_2", UnitId = "demo_elf", Action = "Place", Count = 1, TargetSlot = "2", Delay = 0.5 },
			{ StepId = "demo_3", UnitId = "demo_siren", Action = "Upgrade", TargetLevel = 2, Delay = 1 },
			{ StepId = "demo_4", UnitId = "demo_bulby", Action = "Place", Count = 2, Delay = 1.5 },
			{ StepId = "demo_5", UnitId = "demo_guard", Action = "Place", Count = 1, TargetSlot = "3" },
			{ StepId = "demo_6", UnitId = "demo_elf", Action = "Upgrade", TargetLevel = 3, Enabled = false },
		}
	end
	local AutoPlayPage = Window:AddPage({
		Id = "auto-play",
		Title = "Auto Play",
		Description = "Plan unit placements and upgrades",
		Icon = "play",
	})
	local AutoPlayHost = AutoPlayPage:AddSection({}):AddCard({
		Id = "auto-play-editor",
		Title = "Auto Play",
		Searchable = false,
	})
	AutoPlayHost.header.Visible = false
	AutoPlayHost:AddAutoPlay(autoPlayOptions)

	-- Combat (lazy)

	Window:AddPage({
		Id = "combat",
		Title = "Combat",
		Icon = "sword",
		Build = function(page)
			local Aim = page:AddSection({ Title = "Targeting" })
			local assist = Aim:AddCard({
				Id = "aim-assist",
				Title = "Aim Assist",
				Description = "Gently pull your aim toward the nearest target.",
				Icon = "crosshairs",
				Toggle = true,
				Collapsible = true,
			})
			assist:AddSlider({ Id = "aim-strength", Title = "Strength", Min = 0, Max = 100, Default = 35, Suffix = "%" })
			assist:AddSlider({ Id = "aim-fov", Title = "Field of view", Min = 10, Max = 180, Default = 60, Suffix = "°" })
			assist:AddSegmented({ Id = "aim-part", Title = "Target part", Options = { "Head", "Torso", "Closest" }, Default = "Torso" })
			assist:AddKeybind({ Id = "aim-key", Title = "Hold key", Default = Enum.KeyCode.Q })
			table.insert(tracked, assist)

			local heal = Aim:AddCard({
				Id = "auto-heal",
				Title = "Auto Heal",
				Description = "Use a potion when health drops below the threshold.",
				Icon = "heart",
				Toggle = true,
				Collapsible = true,
			})
			heal:AddSlider({ Id = "heal-threshold", Title = "Health threshold", Min = 5, Max = 95, Default = 40, Suffix = "%" })
			heal:AddDropdown({ Id = "heal-item", Title = "Item", Options = { "Small potion", "Large potion", "Bandage" } })
			table.insert(tracked, heal)

			local Abilities = page:AddSection({ Title = "Abilities", Layout = "Grid" })
			local abilities = {
				{ "Auto Block", "Block incoming hits", "shield-check" },
				{ "Combo Assist", "Chain attacks on time", "lightning-bolt" },
				{ "Auto Dodge", "Dash away from AoE", "person-running" },
				{ "Ability Cooldowns", "Show cooldown timers", "clock" },
				{ "Hit Markers", "Show damage numbers", "crosshairs" },
				{ "Kill Feed", "Show recent eliminations", "list-bulleted" },
			}
			for i, info in abilities do
				local tile = Abilities:AddCard({
					Id = `ability-{i}`,
					Title = info[1],
					Description = info[2],
					Icon = info[3],
					Toggle = true,
				})
				tile:AddSlider({ Id = `ability-{i}-intensity`, Title = "Intensity", Min = 1, Max = 10, Default = 5 })
				table.insert(tracked, tile)
			end
		end,
	})

	-- Movement (lazy)

	Window:AddPage({
		Id = "movement",
		Title = "Movement",
		Icon = "person-running",
		Build = function(page)
			local Speed = page:AddSection({ Title = "Character" })
			local walk = Speed:AddCard({
				Id = "walk-speed",
				Title = "Walk Speed",
				Description = "Change how fast your character walks.",
				Icon = "person-walking",
				Toggle = true,
				Collapsible = true,
				Callback = function(on)
					local humanoid = player and player.Character and player.Character:FindFirstChildOfClass("Humanoid")
					if humanoid then
						humanoid.WalkSpeed = if on then Window:GetFlag("walk-speed-value") else 16
					end
				end,
			})
			walk:AddSlider({
				Id = "walk-speed-value",
				Title = "Speed",
				Min = 16,
				Max = 100,
				Default = 24,
				Callback = function(value)
					local humanoid = player and player.Character and player.Character:FindFirstChildOfClass("Humanoid")
					if humanoid and walk:GetEnabled() then
						humanoid.WalkSpeed = value
					end
				end,
			})
			table.insert(tracked, walk)

			local jump = Speed:AddCard({
				Id = "jump-power",
				Title = "Jump Power",
				Description = "Change how high your character jumps.",
				Icon = "arrow-up-from-line",
				Toggle = true,
				Collapsible = true,
				Callback = function(on)
					local humanoid = player and player.Character and player.Character:FindFirstChildOfClass("Humanoid")
					if humanoid then
						humanoid.UseJumpPower = true
						humanoid.JumpPower = if on then Window:GetFlag("jump-power-value") else 50
					end
				end,
			})
			jump:AddSlider({ Id = "jump-power-value", Title = "Power", Min = 50, Max = 200, Default = 75 })
			table.insert(tracked, jump)

			local Travel = page:AddSection({ Title = "Travel" })
			local waypoint = Travel:AddCard({
				Id = "waypoints",
				Title = "Waypoints",
				Description = "Save a spot and come back to it later.",
				Icon = "location-pin",
				Collapsible = true,
			})
			local saved
			waypoint:AddInput({
				Id = "waypoint-name",
				Title = "Name",
				Placeholder = "Spawn",
				Validate = function(text)
					return #text <= 20 or "Keep names under 20 characters"
				end,
			})
			waypoint:AddButtonRow({ Buttons = {
				{
					Title = "Go to waypoint",
					Variant = "Primary",
					Callback = function()
						local root = player and player.Character and player.Character:FindFirstChild("HumanoidRootPart")
						if root and saved then
							root.CFrame = saved
						else
							Window:Notify({ Title = "No waypoint yet", Content = "Save a position first.", Kind = "warning", Duration = 2 })
						end
					end,
				},
				{
					Title = "Save current position",
					Callback = function()
						local root = player and player.Character and player.Character:FindFirstChild("HumanoidRootPart")
						if root then
							saved = root.CFrame
							Window:Notify({ Title = "Waypoint saved", Content = Window:GetFlag("waypoint-name") ~= "" and Window:GetFlag("waypoint-name") or "Unnamed", Kind = "success", Duration = 2 })
						end
					end,
				},
			} })
			waypoint:AddKeybind({
				Id = "waypoint-key",
				Title = "Teleport key",
				Default = Enum.KeyCode.T,
				OnPress = function()
					local root = player and player.Character and player.Character:FindFirstChild("HumanoidRootPart")
					if root and saved then
						root.CFrame = saved
					end
				end,
			})

			for i, info in {
				{ "Infinite Jump", "Jump again while in the air.", "arrow-large-up" },
				{ "No Clip", "Walk through walls.", "frame-collapsed" },
				{ "Swim Anywhere", "Swim through the air.", "person-swimming" },
				{ "Safe Fall", "Take no fall damage.", "person-falling" },
			} do
				table.insert(tracked, Travel:AddCard({ Id = `travel-{i}`, Title = info[1], Description = info[2], Icon = info[3], Toggle = true }))
			end
		end,
	})

	-- Visuals (lazy, 20+ cards)

	Window:AddPage({
		Id = "visuals",
		Title = "Visuals",
		Icon = "eye",
		Build = function(page)
			local Highlight = page:AddSection({ Title = "Highlights" })
			local hl = Highlight:AddCard({
				Id = "highlights",
				Title = "Player highlights",
				Description = "Outline other players through walls.",
				Icon = "eye",
				Toggle = true,
				Collapsible = true,
			})
			hl:AddColorPicker({ Id = "hl-fill", Title = "Fill colour", Default = Color3.fromRGB(110, 168, 255), Transparency = 0.5 })
			hl:AddColorPicker({ Id = "hl-outline", Title = "Outline colour", Default = Color3.fromRGB(255, 255, 255) })
			hl:AddDropdown({ Id = "hl-teams", Title = "Show", Options = { "Enemies", "Teammates", "Everyone" }, Default = "Enemies" })
			table.insert(tracked, hl)

			local World = page:AddSection({ Title = "World", Description = "Every option below is a separate card to show density and scrolling." })
			local worldOptions = {
				"Full bright", "Remove fog", "Remove shadows", "Day time lock", "Clear weather",
				"Show hitboxes", "Item labels", "Chest markers", "Rare spawn alerts", "Distance labels",
				"Health bars", "Name tags", "Tracer lines", "Crosshair", "FPS counter",
				"Ping display", "Low graphics", "Disable particles", "Hide UI in screenshots", "Motion blur off",
			}
			for i, name in worldOptions do
				local card = World:AddCard({
					Id = `world-{i}`,
					Title = name,
					Description = `Turn {string.lower(name)} on or off.`,
					Toggle = true,
					Collapsible = i % 4 == 0,
				})
				if i % 4 == 0 then
					card:AddSlider({ Id = `world-{i}-amount`, Title = "Amount", Min = 0, Max = 1, Step = 0.05, Default = 0.5 })
				end
				table.insert(tracked, card)
			end

			local Camera = page:AddSection({ Title = "Camera" })
			local fov = Camera:AddCard({ Id = "camera-fov", Title = "Field of view", Icon = "video-camera", Collapsible = true })
			fov:AddSlider({
				Id = "camera-fov-value",
				Title = "Degrees",
				Min = 50,
				Max = 120,
				Default = 70,
				Callback = function(value)
					workspace.CurrentCamera.FieldOfView = value
				end,
			})
		end,
	})

	-- Miscellaneous

	local Misc = Window:AddPage({ Id = "misc", Title = "Miscellaneous", Icon = "three-dots-horizontal", Group = 2 })

	local Toasts = Misc:AddSection({ Title = "Notifications" })
	local toastCard = Toasts:AddCard({
		Id = "toasts",
		Title = "Notification preview",
		Description = "Send a sample of each notification style.",
		Icon = "bell",
		Collapsible = true,
		DefaultExpanded = true,
	})
	local toastButtons = {}
	for _, kind in { "info", "success", "warning", "error" } do
		local name = `{string.upper(string.sub(kind, 1, 1))}{string.sub(kind, 2)}`
		table.insert(toastButtons, {
			Title = name,
			Callback = function()
				Window:Notify({
					Title = `{name} notification`,
					Content = "This is how this style looks.",
					Kind = kind,
				})
			end,
		})
	end
	table.insert(toastButtons, {
		Title = "With actions",
		Variant = "Primary",
		Callback = function()
			Window:Notify({
				Title = "Update ready",
				Content = "Restart to apply the new settings.",
				Duration = 0,
				Actions = {
					{ Text = "Restart", Callback = function()
						Window:Notify({ Title = "Restarted", Kind = "success", Duration = 2 })
					end },
					{ Text = "Later" },
				},
			})
		end,
	})
	toastCard:AddButtonRow({ Buttons = toastButtons })

	local Media = Misc:AddSection({ Title = "Media" })
	local mediaCard = Media:AddCard({
		Id = "sprite-demo",
		Title = "Animated image",
		Description = "Sprite sheets play like GIFs. Replace the asset with your own sheet.",
		Icon = "image",
		Collapsible = true,
	})
	mediaCard:AddParagraph({
		Content = "Roblox can't play GIF files. Export your GIF as a grid of frames (a sprite sheet), upload it, then pass FrameSize, Columns and Frames. See README for the steps.",
	})
	local sprite = mediaCard:AddAnimatedImage({
		Image = "rbxasset://textures/StudioSharedUI/arrowSpritesheet.png",
		FrameSize = Vector2.new(12, 12),
		Columns = 4,
		Frames = 4,
		FPS = 4,
		Loop = true,
		Autoplay = true,
		Height = 64,
	})
	mediaCard:AddButton({
		Title = "Pause / play",
		Callback = function()
			if sprite.animation:IsPlaying() then
				sprite:Pause()
			else
				sprite:Play()
			end
		end,
	})

	local Notes = Misc:AddSection({ Title = "Notes" })
	local notes = Notes:AddCard({ Id = "notes", Title = "Session notes", Icon = "pencil", Collapsible = true })
	notes:AddInput({ Id = "notes-text", Title = "Note", Placeholder = "Type and press Enter", Width = 240 })

	-- Settings

	-- Footer pins the page to the bottom of the sidebar, below the scrolling list.
	local Settings = Window:AddPage({ Id = "settings", Title = "Settings", Icon = "gear", Group = 2, Footer = true })

	local Appearance = Settings:AddSection({ Title = "Appearance" })
	local appearance = Appearance:AddCard({
		Id = "appearance",
		Title = "Appearance",
		Description = "Theme, motion and interface size.",
		Icon = "paint-brush",
		Collapsible = true,
		DefaultExpanded = true,
	})
	appearance:AddSegmented({
		Id = "theme",
		Title = "Theme",
		Options = { "Dark", "Light" },
		Default = "Dark",
		Callback = function(name)
			Window:SetTheme(name)
		end,
	})
	appearance:AddColorPicker({
		Id = "accent",
		Title = "Accent colour",
		Default = Color3.fromRGB(110, 168, 255),
		Callback = function(color)
			Window:SetAccent(color)
		end,
	})
	appearance:AddSlider({
		Id = "glass-transparency",
		Title = "Glass",
		Description = "How much of the game shows through the window.",
		Min = 0,
		Max = 60,
		Step = 5,
		Default = 20,
		Suffix = "%",
		Callback = function(value)
			Window:SetGlass(value / 100)
		end,
	})
	appearance:AddSlider({
		Id = "glass-blur",
		Title = "Background blur",
		Min = 0,
		Max = 40,
		Default = 20,
		Callback = function(value)
			Window:SetBlurSize(value)
		end,
	})
	appearance:AddToggle({
		Id = "reduced-motion",
		Title = "Reduce motion",
		Description = "Turn off most animations.",
		Callback = function(on)
			Window:SetReducedMotion(on)
		end,
	})
	appearance:AddSlider({
		Id = "ui-scale",
		Title = "Interface size",
		Min = 0.8,
		Max = 1.2,
		Step = 0.05,
		Default = 1,
		Suffix = "×",
		Callback = function(value)
			Window:SetScale(value)
		end,
	})

	local Keys = Settings:AddSection({ Title = "Shortcuts" })
	local shortcuts = Keys:AddCard({
		Id = "shortcuts",
		Title = "Shortcuts",
		Description = "Ctrl+K always opens search.",
		Icon = "keyboard",
		Collapsible = true,
		DefaultExpanded = true,
	})
	shortcuts:AddKeybind({
		Id = "toggle-key",
		Title = "Show or hide window",
		Default = Enum.KeyCode.RightShift,
		Callback = function(key)
			Window:SetToggleKey(key)
		end,
	})

	local Data = Settings:AddSection({ Title = "Data" })
	local config = Data:AddCard({ Id = "config", Title = "Configuration", Icon = "floppy-disk", Collapsible = true })
	local exported
	config:AddButtonRow({ Buttons = {
		{
			Title = "Copy current config",
			Callback = function()
				exported = Window:ExportConfig()
				local count = 0
				for _ in exported do
					count += 1
				end
				Window:Notify({ Title = "Config saved", Content = `{count} values stored for this session.`, Kind = "success", Duration = 2 })
			end,
		},
		{
			Title = "Restore saved config",
			Callback = function()
				if exported then
					Window:ImportConfig(exported)
					Window:Notify({ Title = "Config restored", Kind = "success", Duration = 2 })
				else
					Window:Notify({ Title = "Nothing saved yet", Content = "Copy the current config first.", Kind = "warning", Duration = 2 })
				end
			end,
		},
	} })

	local About = Settings:AddSection({ Title = "About" })
	local about = About:AddCard({ Title = "MacUI", Description = "Raycast-inspired UI library for Roblox.", Icon = "circle-i" })
	about:AddLabel({ Title = "Version", Value = UI.Version })

	-- ponytail: polls once a second; switch to OnFlagChanged per card if this ever matters.
	task.spawn(function()
		while not Window.destroyed do
			refreshActivity()
			task.wait(1)
		end
	end)

	if not Window:GetFlag("open-on-join.enabled") then
		Window:Hide()
	end

	return Window
end

end)()
return buildDemo()
