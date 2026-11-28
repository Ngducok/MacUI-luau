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
