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
