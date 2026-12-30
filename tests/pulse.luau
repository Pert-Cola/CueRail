-- Template run by tests/playground.cjs with each exported example.
local library = require("../src/CueRail")
-- INSERT TIMES HERE
local function run(interrupt)
    local widgets, dismissed, colors = {}, 0, {}
    local function signal()
        local event = {}
        function event:Connect(callback)
            assert(self.fn == nil)
            self.fn = callback
            return {Disconnect = function() self.fn = nil end}
        end
        return event
    end
    local Instance = {new = function(kind)
        local object = {Destroying = signal()}
        if kind == "Frame" then
            setmetatable(object, {__newindex = function(t, key, value)
                if key == "BackgroundColor3" then table.insert(colors, value)
                else rawset(t, key, value) end
            end, __index = function(_, key)
                if key == "BackgroundColor3" then return colors[#colors] end
                return nil
            end})
        end
        widgets[kind] = object
        return object
    end}
    local function identity(firstValue) return firstValue end
    local Vector2, UDim2, Color3, ColorSequence = {new = identity},
        {fromOffset = identity, fromScale = identity, new = identity},
        {fromRGB = identity, new = identity}, {new = identity}
    local Enum = {Font = {GothamBold = "GothamBold"}}
    local heartbeat = signal()
    local game = {Heartbeat = heartbeat, LocalPlayer = {WaitForChild = identity}}
    function game:GetService() return self end
    function game:WaitForChild(name) return name end
    function game:AddItem(item, lifetime)
        assert(item == widgets.ScreenGui and lifetime == 0.6)
        dismissed += 1
    end
    local function require(name)
        assert(name == "CueRail")
        return library
    end
    do
        -- INSERT EXAMPLE HERE
    end
    assert(colors[#colors] == 105)
    heartbeat.fn(first - 0.01)
    assert(widgets.TextLabel.Text == "Pulses  0 / 2")
    if interrupt then
        widgets.ScreenGui.Destroying.fn()
        assert(dismissed == 0)
    else
        heartbeat.fn(second - first + 0.02)
        assert(widgets.TextLabel.Text == "Pulses  2 / 2")
        assert(#colors == 4 and colors[3] == 39 and colors[4] == 167)
        heartbeat.fn(finish - second - 0.01)
        assert(dismissed == 1)
    end
    assert(colors[#colors] == 39 and heartbeat.fn == nil)
end
run(true)
run(false)
