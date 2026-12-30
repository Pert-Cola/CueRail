-- LocalScript in StarterPlayerScripts. Put CueRail in ReplicatedStorage.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local playerGui = game:GetService("Players").LocalPlayer:WaitForChild("PlayerGui")
local CueRail = require(ReplicatedStorage:WaitForChild("CueRail"))

local plan = CueRail.compile({
    {name = "Charge", at = 0, duration = 1.2},
    {name = "Pulse", at = 1.2},
    {name = "Glow", at = 1.2, duration = 0.6},
    {name = "Pulse", at = 2},
    {name = "Glow", at = 2, duration = 1.2},
    {name = "Dismiss", at = 3.2},
})

local gui = Instance.new("ScreenGui")
gui.Name = "CueRailPulse"
gui.ResetOnSpawn = false
gui.Parent = playerGui

local gem = Instance.new("Frame")
gem.Size = UDim2.fromOffset(60, 60)
gem.AnchorPoint = Vector2.new(0.5, 0.5)
gem.Position = UDim2.fromScale(0.5, 0.45)
gem.Rotation = 45
gem.BorderSizePixel = 0
gem.BackgroundColor3 = Color3.fromRGB(39, 49, 70)
gem.Parent = gui

local shading = Instance.new("UIGradient")
shading.Rotation = 45
shading.Color = ColorSequence.new(Color3.new(1, 1, 1), Color3.new(0.4, 0.55, 0.8))
shading.Parent = gem

local label = Instance.new("TextLabel")
label.AnchorPoint = Vector2.new(0.5, 0.5)
label.Position = UDim2.new(0.5, 0, 0.45, 80)
label.Size = UDim2.fromOffset(155, 32)
label.BackgroundColor3 = Color3.fromRGB(19, 25, 39)
label.BorderSizePixel = 0
label.TextColor3 = Color3.fromRGB(255, 172, 103)
label.Font = Enum.Font.GothamBold
label.TextSize = 17
label.Text = "Pulses  0 / 2"
label.Parent = gui

local hits = 0
local playback = plan:newPlayer(function(cue)
    if cue.name == "Dismiss" then
        game:GetService("Debris"):AddItem(gui, 0.6)
        return nil
    elseif cue.name == "Pulse" then
        hits += 1
        label.Text = "Pulses  " .. hits .. " / 2"
        return nil
    end
    local previous = gem.BackgroundColor3
    gem.BackgroundColor3 = if cue.name == "Charge"
        then Color3.fromRGB(105, 228, 201)
        else Color3.fromRGB(167, 162, 255)
    return function()
        gem.BackgroundColor3 = previous
    end
end)

-- Keep the result visible for a moment, then release the whole HUD.
gui.Destroying:Connect(function() playback:cancel() end)
playback:bind(RunService.Heartbeat)
