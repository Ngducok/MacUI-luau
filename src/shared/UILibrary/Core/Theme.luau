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
