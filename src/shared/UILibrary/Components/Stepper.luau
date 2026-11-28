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
