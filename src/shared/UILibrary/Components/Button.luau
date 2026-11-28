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
