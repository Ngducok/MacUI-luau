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
