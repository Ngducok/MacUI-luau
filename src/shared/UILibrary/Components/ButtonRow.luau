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
