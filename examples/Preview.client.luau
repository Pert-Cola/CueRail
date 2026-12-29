-- Put in StarterPlayerScripts with CueRail under ReplicatedStorage.
-- Preview uses only local GUI instances. It does not need uploaded assets.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local CueRail = require(game:GetService("ReplicatedStorage"):WaitForChild("CueRail"))

local colors = {
    Color3.fromRGB(105, 228, 201),
    Color3.fromRGB(255, 172, 103),
    Color3.fromRGB(167, 162, 255),
}
local cues = {
    { name = "Charge", at = 0, duration = 1.2 },
    { name = "Pulse", at = 1.2 },
    { name = "Glow", at = 1.2, duration = 0.6 },
    { name = "Pulse", at = 2.0 },
    { name = "Glow", at = 2.0, duration = 1.2 },
}
local lanes = { Charge = 1, Pulse = 2, Glow = 3 }
local plan = CueRail.compile(cues)
local paper = Color3.fromRGB(237, 241, 252)
local muted = Color3.fromRGB(160, 174, 197)
local ink = Color3.fromRGB(19, 25, 39)
local track = Color3.fromRGB(39, 49, 70)

local function widget(class, parent, props)
    local object = Instance.new(class)
    for k, v in pairs(props) do object[k] = v end
    object.Parent = parent
    return object
end

local function block(parent, x, y, width, height, color, radius)
    local object = widget("Frame", parent, {
        Position = UDim2.fromOffset(x, y), Size = UDim2.fromOffset(width, height),
        BackgroundColor3 = color, BorderSizePixel = 0,
    })
    if radius then widget("UICorner", object, {CornerRadius = UDim.new(0, radius)}) end
    return object
end

local function label(parent, text, x, y, width, size, color)
    return widget("TextLabel", parent, {
        Position = UDim2.fromOffset(x, y), Size = UDim2.fromOffset(width, 30),
        Text = text, TextSize = size, Font = Enum.Font.GothamMedium, TextColor3 = color,
        BackgroundTransparency = 1, TextXAlignment = Enum.TextXAlignment.Left,
    })
end

local gui = widget("ScreenGui", Players.LocalPlayer:WaitForChild("PlayerGui"), {
    Name = "CueRailPreview", ResetOnSpawn = false, ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
})
local panel = block(gui, 0, 0, 520, 344, ink, 20)
panel.AnchorPoint = Vector2.new(0.5, 0.5)
panel.Position = UDim2.fromScale(0.5, 0.5)
local scale = widget("UIScale", panel, {})
local function fit()
    scale.Scale = math.min(1, gui.AbsoluteSize.X / 544, gui.AbsoluteSize.Y / 368)
end
gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit)
fit()

local function button(text, x, y, width, primary)
    local buttonObject = widget("TextButton", panel, {
        Text = text, Position = UDim2.fromOffset(x, y), Size = UDim2.fromOffset(width, 42),
        TextSize = 16, Font = Enum.Font.GothamBold, BorderSizePixel = 0,
        BackgroundColor3 = if primary then colors[1] else track,
        TextColor3 = if primary then ink else paper,
    })
    widget("UICorner", buttonObject, {CornerRadius = UDim.new(0, 10)})
    return buttonObject
end

label(panel, "CueRail", 26, 19, 140, 24, paper)
local timeText = label(panel, "", 191, 20, 240, 16, muted)
timeText.TextXAlignment = Enum.TextXAlignment.Right
local close = button("×", 450, 13, 44, false)
local labels = {}
for i, name in ipairs({"Charge", "Pulse", "Glow"}) do
    local y = 80 + (i - 1) * 44
    labels[i] = label(panel, name, 26, y - 4, 90, 16, muted)
    block(panel, 126, y, 368, 22, track, 6)
end
for _, cue in ipairs(cues) do
    local i = lanes[cue.name]
    local x = 126 + 368 * cue.at / plan.duration
    local width = if cue.duration then 368 * cue.duration / plan.duration else 6
    block(panel, if cue.duration then x else x - 3, 80 + (i - 1) * 44, width, 22, colors[i], 5)
end
local playhead = block(panel, 126, 70, 2, 130, paper)
local hits = label(panel, "", 26, 213, 200, 17, colors[2])
local status = label(panel, "", 224, 213, 270, 15, muted)
status.TextXAlignment = Enum.TextXAlignment.Right
local toggle = button("Play", 26, 273, 144, true)
local restart = button("Restart", 188, 273, 144, false)
local jump = button("+500 ms", 350, 273, 144, false)

local count = 0
local playing = false
local player

local function onCue(cue)
    if cue.name == "Pulse" then
        count += 1
        return nil
    end
    local i = lanes[cue.name]
    labels[i].TextColor3 = colors[i]
    return function()
        labels[i].TextColor3 = muted
    end
end

local function draw()
    local t = player:time()
    if player:isDone() then playing = false end
    playhead.Position = UDim2.fromOffset(126 + 368 * t / plan.duration, 70)
    hits.Text = "Pulses fired   " .. count
    timeText.Text = string.format("%.2f  /  %.2f s", t, plan.duration)
    local window = plan:sample(t)[1]
    status.Text = if player:isDone() then "Finished" elseif window then window.name else "Between cues"
    toggle.Text = if playing then "Pause" elseif player:isDone() then "Replay" else "Play"
end

local function reset()
    if player then player:cancel() end
    count = 0
    player = plan:newPlayer(onCue)
    player:advance(0)
    playing = true
    draw()
end

reset()
toggle.Activated:Connect(function()
    if player:isDone() then reset() else playing = not playing end
    draw()
end)
restart.Activated:Connect(reset)
jump.Activated:Connect(function()
    if player:isDone() then reset() end
    playing = false
    player:advance(0.5)
    draw()
end)
local clock = RunService.Heartbeat:Connect(function(dt)
    if playing then
        player:advance(dt)
        draw()
    end
end)
gui.Destroying:Connect(function()
    clock:Disconnect()
    player:cancel()
end)
close.Activated:Connect(function() gui:Destroy() end)
