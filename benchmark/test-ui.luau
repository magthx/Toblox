-- WARNING: deletes every ScreenGui in StarterGui. Run only in an empty test place.
for _, c in game.StarterGui:GetChildren() do if c:IsA("ScreenGui") then c:Destroy() end end
game:GetService("StudioDeviceSimulatorService"):StopSimulationAsync()
local function make(class, name, parent, props)
	local o = Instance.new(class) o.Name = name
	for k, v in props or {} do o[k] = v end
	o.Parent = parent return o
end
local px = UDim2.fromOffset
local gui = make("ScreenGui", "ABTest", game.StarterGui)
local panel = make("Frame", "Panel", gui, { Size = px(900, 500), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5) })
make("TextButton", "CloseButton", panel, { Position = px(20, 20), Size = px(24, 24), Text = "X", TextSize = 14 })
make("TextLabel", "Description", panel, { Position = px(60, 20), Size = px(80, 20), TextSize = 14, Text = "This is an extremely long description that does not fit in an 80x20 label at TextSize 14 and therefore overflows its box" })
make("TextButton", "Accept", panel, { Position = px(100, 200), Size = px(150, 40), ZIndex = 2, Text = "Accept", TextSize = 14 })
make("TextButton", "Cancel", panel, { Position = px(115, 215), Size = px(150, 40), ZIndex = 3, Text = "Cancel", TextSize = 14 })
local list = make("ScrollingFrame", "Rewards", panel, { Position = px(400, 100), Size = px(300, 300), CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y })
for i = 1, 6 do make("TextLabel", "Reward" .. i, list, { Position = px(0, (i - 1) * 44), Size = px(280, 40), Text = "Reward " .. i, TextSize = 14 }) end
make("Frame", "Spacer", list, { Position = px(0, 900), Size = px(10, 10), BackgroundTransparency = 1 })
make("TextButton", "Overlay", panel, { Position = px(400, 420), Size = px(150, 50), Text = "Claim", TextSize = 14 })
make("TextButton", "Catcher", panel, { Position = px(400, 420), Size = px(150, 50), Text = "", BackgroundTransparency = 1, ZIndex = 5 })
return "reset"
