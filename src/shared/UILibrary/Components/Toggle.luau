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
