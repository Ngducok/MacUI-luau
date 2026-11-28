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
