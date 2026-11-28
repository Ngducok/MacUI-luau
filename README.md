# MacUI

A Roblox UI library in Luau, styled after macOS and Raycast. It gives you a frosted-glass window with traffic-light controls, a searchable sidebar, a <kbd>Ctrl</kbd>+<kbd>K</kbd> command palette and a full set of native GUI controls. The same API works in executors and in normal LocalScripts.

**[Read the documentation →](https://ngducok.github.io/MacUI-luau/)**

![MacUI preview](demo/demo.png)

Video showcase: https://github.com/user-attachments/assets/2439410c-05e0-4fcb-afd7-d058cc3f6f93

## Features

- **Window:** macOS close, minimize and zoom buttons; drag and corner resize; a toggle key; back and forward history; scaling that fits small screens.
- **Frosted glass:** translucent window and sidebar over a blurred world, glass panes with a light-catching rim, and an outline shadow. You can change the glass, blur and accent colour while the window is open.
- **Navigation:** pages with icons, badges and groups; sidebar search across every page, card and control; a command palette.
- **Controls:**
  - Toggle, Slider, Stepper, Segmented, Dropdown (single or multi), Input, Keybind, Color picker and Button
  - Label, Paragraph, Status, Progress and Image
  - larger composite elements: Priority selector, Update log and an Auto Play queue editor
- **Themes:** Dark and Light presets, custom themes, a custom accent colour with automatic readable text, and reduced motion.
- **Saved settings:** every bound control is a flag you can read, set, watch, export and import. A persistence adapter you supply (file, remote or anything else) saves them.
- **Mobile:** touch input, a sidebar drawer on narrow screens and a floating launcher button.

## What's new in 2.0

- Frosted-glass surfaces that you can change while the window is open: `Window:SetGlass`, `Window:SetBlurSize` and `Window:SetAccent` (or `MacUI:SetAccent` for every window).
- New controls: `Card:AddStepper`, `Card:AddSegmented`, `Card:AddButtonRow` and the `Card:AddAutoPlay` queue editor.
- Text on the accent colour stays readable: navy on the dark theme's pastel blue, and with a custom accent, navy or white, whichever has more contrast.

**Upgrading from 1.x:** no methods or options were removed, so existing scripts keep working. The defaults are a little glassier (`BackgroundTransparency` 0.1 → 0.2, `BlurSize` 14 → 20); pass the old values to `CreateWindow` to keep them, or `Acrylic = false` for opaque surfaces.

## Quick start

Run this in an executor while you are in a Roblox experience:

```lua
local MacUI = loadstring(game:HttpGet("https://raw.githubusercontent.com/Ngducok/MacUI-luau/main/dist/MacUI.luau"))()

local Window = MacUI:CreateWindow({
    Size = UDim2.fromOffset(860, 520),
    ToggleKey = Enum.KeyCode.RightShift,
})

local General = Window:AddPage({ Id = "general", Title = "General", Icon = "gear" })
local Card = General:AddSection({ Title = "Appearance" }):AddCard({
    Id = "interface", Title = "Interface", Icon = "paint-brush",
})

Card:AddSegmented({
    Id = "theme", Title = "Theme", Options = { "Dark", "Light" }, Default = "Dark",
    Callback = function(name) Window:SetTheme(name) end,
})
Card:AddSlider({
    Id = "glass", Title = "Glass", Min = 0, Max = 60, Default = 20, Suffix = "%",
    Callback = function(value) Window:SetGlass(value / 100) end,
})
Card:AddButton({
    Title = "Say hello", Variant = "Primary",
    Callback = function()
        Window:Notify({ Title = "MacUI", Content = "Ready to use.", Kind = "success" })
    end,
})
```

<kbd>Right Shift</kbd> shows and hides the window, and <kbd>Ctrl</kbd>+<kbd>K</kbd> opens the command palette.

To see every component at once, run the full demo:

```lua
loadstring(game:HttpGet("https://raw.githubusercontent.com/Ngducok/MacUI-luau/main/examples/executor.luau"))()
```

The `main` URL always loads the latest version. To pin one, replace `main` with a release tag such as `v2.0.0`, or with a commit SHA.

## Roblox Studio

1. Copy `src/shared/UILibrary` into ReplicatedStorage as a ModuleScript with its child modules, and rename it `MacUI` if you like. With Rojo, map the folder to that location.
2. Require it from a **LocalScript**:

```lua
local MacUI = require(game:GetService("ReplicatedStorage"):WaitForChild("MacUI"))
local Window = MacUI:CreateWindow()
local Home = Window:AddPage({ Id = "home", Title = "Home", Icon = "house" })
Home:AddSection({ Title = "Status" }):AddCard({ Title = "Welcome" })
```

## How it fits together

The building blocks nest as **Window → Page → Section → Card → controls**.

```lua
local Farm = Window:AddPage({ Id = "farm", Title = "Farm", Icon = "lightning-bolt" })
local Card = Farm:AddSection({ Title = "Automation" }):AddCard({
    Id = "auto-farm", Title = "Auto Farm", Description = "Collect drops nearby.",
    Toggle = true, Default = false, Collapsible = true,
})

Card:AddStepper({ Id = "targets", Title = "Targets at once", Min = 1, Max = 5, Default = 1 })
Card:AddDropdown({ Id = "zone", Title = "Zone", Options = { "Forest", "Desert", "Snow" }, Default = "Forest" })
Card:AddKeybind({ Id = "farm-key", Title = "Toggle key", Default = Enum.KeyCode.F })

-- Every Id is a flag: read it, change it, or react to it from anywhere.
print(Window:GetFlag("targets"))
Window:OnFlagChanged("zone", function(zone) print("Zone:", zone) end)
```

A card's own toggle is saved as `<Id>.enabled` (here `auto-farm.enabled`).

## Glass, themes and accent

```lua
local Window = MacUI:CreateWindow({
    Acrylic = true,               -- frosted glass; false gives opaque surfaces
    BackgroundTransparency = 0.2, -- how much of the blurred world shows through
    BlurSize = 20,                -- 0 to 56
    Theme = "Dark",               -- "Dark", "Light" or a theme you registered
})

Window:SetGlass(0.35)
Window:SetBlurSize(28)
Window:SetAccent(Color3.fromRGB(255, 120, 180)) -- text on the accent turns navy or white, whichever reads better
Window:SetAccent(nil)                           -- back to the theme's accent
```

Roblox can only blur the 3D world, not other UI. Popups, menus and notifications therefore stay nearly solid so they remain readable.

## Saving settings

Values last only for the session unless you pass a persistence adapter:

```lua
local HttpService = game:GetService("HttpService")
local path = "MacUI-settings.json"

local Window = MacUI:CreateWindow({
    Persistence = {
        Delay = 2, -- seconds to wait before saving after a change
        Load = function()
            return if isfile(path) then HttpService:JSONDecode(readfile(path)) else {}
        end,
        Save = function(data)
            writefile(path, HttpService:JSONEncode(data))
        end,
    },
})
```

`Window:ExportConfig()` and `Window:ImportConfig(data)` copy every saved value in or out at once. The [documentation](https://ngducok.github.io/MacUI-luau/#persistence) has a safer file adapter that refuses to overwrite a damaged file, and an adapter that uses your own remotes.

## Repository

| Path | What it is |
| --- | --- |
| [`dist/MacUI.luau`](dist/MacUI.luau) | Single-file bundle for executors, built from the source. |
| [`examples/executor.luau`](examples/executor.luau) | The full demo with the library bundled in, so it needs no second download. |
| [`src/shared/UILibrary`](src/shared/UILibrary) | Modular source for Roblox Studio. |
| [`index.html`](index.html) | The documentation site, as one self-contained file. |

## Documentation

The **[documentation](https://ngducok.github.io/MacUI-luau/)** lists every window option, control option, method and theme token, and includes copyable Luau examples and a troubleshooting section.

## Report bugs

https://discord.com/users/1005115822152351788
