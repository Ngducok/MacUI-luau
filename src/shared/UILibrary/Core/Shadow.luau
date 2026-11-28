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
