local Core = script.Parent.Parent.Core
local Theme = require(Core.Theme)
local Factory = require(Core.Factory)
local Util = require(Core.Util)
local PopupManager = require(script.Parent.PopupManager)
local Button = require(script.Parent.Parent.Components.Button)

local Dialog = {}

export type Options = {
	Title: string,
	Content: string?,
	ConfirmText: string?,
	CancelText: string?,
	Destructive: boolean?,
	WindowLocal: boolean?,
	OnConfirm: (() -> ())?,
	OnCancel: (() -> ())?,
}

function Dialog.confirm(popups, within: GuiObject, options: Options)
	local surface = PopupManager.surface(360, { Name = "Dialog" })
	local layer, dimmer, place
	local blocked = {}
	if options.WindowLocal then
		local zIndex = 1
		for _, child in within:GetChildren() do
			if child:IsA("GuiObject") then
				zIndex = math.max(zIndex, child.ZIndex + 1)
				blocked[child] = child.Interactable
				child.Interactable = false
			end
		end
		layer = Factory.new("Frame", { Name = "WindowModalLayer", Size = UDim2.fromScale(1, 1),
			BackgroundTransparency = 1, ZIndex = zIndex, Parent = within })
		layer:SetAttribute("NoWindowDrag", true)
		local corner = within:FindFirstChildOfClass("UICorner")
		dimmer = Factory.new("Frame", { Name = "WindowDimmer", Size = UDim2.fromScale(1, 1),
			BackgroundColor3 = Color3.fromRGB(0, 0, 0), BackgroundTransparency = 1, Parent = layer },
			{ Factory.new("UICorner", { CornerRadius = if corner then corner.CornerRadius else UDim.new(0, Theme.get("RadiusWindow")) }) })
		-- The window already supplies UIScale; relative geometry follows movement and resizing.
		surface.Size = UDim2.new(1, -24, 0, 0)
		Factory.new("UISizeConstraint", { MaxSize = Vector2.new(360, math.huge), Parent = surface })
		place = function()
			surface.AnchorPoint = Vector2.new(0.5, 0.5)
			surface.Position = UDim2.fromScale(0.5, 0.5)
		end
	end
	surface:FindFirstChildOfClass("UICorner").CornerRadius = UDim.new(0, 16)
	Factory.list(6).Parent = surface
	Factory.padding(18).Parent = surface

	Factory.text({
		Text = options.Title,
		Typography = "WindowTitle",
		Size = UDim2.new(1, 0, 0, 24),
		LayoutOrder = 1,
		Parent = surface,
	})
	if options.Content then
		Factory.text({
			Text = options.Content,
			TextWrapped = true,
			TextTruncate = Enum.TextTruncate.None,
			Size = UDim2.fromScale(1, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			LayoutOrder = 2,
			Parent = surface,
			Theme = { TextColor3 = "TextSecondary" },
		})
	end

	local actions = Factory.new("Frame", {
		Size = UDim2.new(1, 0, 0, 40),
		BackgroundTransparency = 1,
		LayoutOrder = 3,
		Parent = surface,
	}, {
		Factory.padding(12, 0, 0, 0),
		Factory.list(8, true, { HorizontalAlignment = Enum.HorizontalAlignment.Right }),
	})

	local popup
	local decided = false
	local function finish(confirmed: boolean)
		if decided then
			return
		end
		decided = true
		popup.close()
		Util.safeCall(if confirmed then options.OnConfirm else options.OnCancel)
	end

	local cancel = Button.make({ Text = options.CancelText or "Cancel", Variant = "Ghost", LayoutOrder = 1 })
	cancel.Parent = actions
	cancel.Activated:Connect(function()
		finish(false)
	end)

	local confirm = Button.make({
		Text = options.ConfirmText or "Confirm",
		-- A destructive confirmation is the one place a filled red button belongs.
		Variant = if options.Destructive then "Danger" else "Primary",
		LayoutOrder = 2,
	})
	confirm.Parent = actions
	confirm.Activated:Connect(function()
		finish(true)
	end)

	popup = popups:open({
		content = surface,
		within = within,
		placement = "center",
		modal = true,
		layer = layer,
		backdrop = dimmer,
		scale = if options.WindowLocal then 1 else nil,
		place = place,
		shadow = "Large",
		radius = 16,
		onClose = function()
			if layer then
				layer:Destroy()
				for child, interactable in blocked do
					if child.Parent == within then child.Interactable = interactable end
				end
			end
			if not decided then
				decided = true
				Util.safeCall(options.OnCancel)
			end
		end,
	})
	return popup
end

return Dialog
