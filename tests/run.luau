-- Run with the Luau CLI from the repository root.
local CueRail = require("../src/CueRail")
local count = 0

local function test(name, fn)
    local ok, err = pcall(fn)
    if not ok then
        error(name .. " failed: " .. tostring(err), 0)
    end
    count += 1
    print("ok", count, name)
end

local function same(a, b)
    assert(a == b, "expected " .. tostring(b) .. ", got " .. tostring(a))
end

local function near(a, b)
    assert(math.abs(a - b) < 1e-8, "timing mismatch: " .. a .. " vs " .. b)
end

local function fails(fn, contains)
    local ok, err = pcall(fn)
    assert(not ok, "expected an error")
    if contains then
        assert(string.find(tostring(err), contains, 1, true), tostring(err))
    end
end

local function pulse()
    local signal = { disconnects = 0 }
    function signal:Connect(fn)
        assert(not self.fn)
        self.fn = fn
        return { Disconnect = function()
            self.disconnects += 1
            self.fn = nil
        end }
    end
    function signal:step(dt)
        if self.fn then self.fn(dt) end
    end
    return signal
end

local function logged(cues)
    local events, offsets = {}, {}
    local plan = CueRail.compile(cues)
    local player = plan:newPlayer(function(cue, offset)
        table.insert(offsets, offset)
        table.insert(events, cue.name)
        if cue.duration then
            return function() table.insert(events, "-" .. cue.name) end
        end
        return nil
    end)
    return player, function() return table.concat(events, " ") end, offsets
end

test("bad input is rejected before playback", function()
    local invalid = {
        {}, { [2] = {at = 0, name = "gap"} }, {a = {}}, {true},
        {{at = 1}}, {{at = 0, name = " "}}, {{at = -1, name = "x"}},
        {{at = 0/0, name = "x"}}, {{at = math.huge, name = "x"}},
        {{at = 0, name = "x", duration = 0}}, {{at = 0, name = "x", duration = -1}},
        {{at = 0, name = "x", duration = 1e-9}}, {{at = 0, name = "x", duration = false}},
        {{at = 0, name = "x", duration = math.huge}}, {{at = 1e308, name = "x", duration = 1e308}},
    }
    local sparse = setmetatable({[1] = {at = 0, name = "x"}, [3] = {at = 1, name = "gap"}}, {
        __iter = function(self) return next, {self[1]} end,
    })
    table.insert(invalid, sparse)
    for _, input in ipairs(invalid) do
        fails(function() CueRail.compile(input) end)
    end
end)

test("plans snapshot the source and freeze their records", function()
    local input = {{at = 0, duration = 1, name = "lamp"}}
    local plan = CueRail.compile(input)
    input[1].name = "changed"
    same(plan:sample(0)[1].name, "lamp")
    fails(function() plan:sample(0)[1].name = "changed" end)
    fails(function() plan.duration = 0 end)
    local result = plan:sample(0)
    table.clear(result)
    same(#plan:sample(0), 1)
end)

test("points at zero fire exactly once", function()
    local p, log = logged({{at = 0, name = "a"}, {at = 0, name = "b"}})
    same(log(), "")
    p:advance(0)
    p:advance(0)
    same(log(), "a b")
    same(p:isDone(), true)
end)

test("late frames catch points, skip stale windows and retain full lateness", function()
    local p, log, offsets = logged({
        {at = 0.3, name = "b"}, {at = 0.1, name = "a"},
        {at = 0.1, duration = 0.1, name = "stale"},
    })
    p:advance(1)
    same(log(), "a b")
    near(offsets[1], 0.9)
    near(offsets[2], 0.7)
    near(p:time(), 0.3)
end)

test("ties close before opening in declaration order", function()
    local p, log = logged({
        {at = 0.3, name = "c"}, {at = 0.3, name = "d", duration = 0.2},
        {at = 0.1, name = "a", duration = 0.2}, {at = 0, name = "b", duration = 0.3},
    })
    p:advance(0.1)
    p:advance(0.2)
    same(log(), "b a -a -b c d")
    p:advance(0.2)
    same(log(), "b a -a -b c d -d")
end)

test("duplicate names have separate lifetimes", function()
    local p, log = logged({{at = 0, name = "x", duration = 3}, {at = 1, name = "x", duration = 1}})
    p:advance(1)
    p:advance(1)
    same(log(), "x x -x")
    p:cancel()
    same(log(), "x x -x -x")
end)

test("sample excludes points and the right edge", function()
    local plan = CueRail.compile({
        {at = 0.2, duration = 0.5, name = "late"}, {at = 0, name = "shot"},
        {at = 0, duration = 0.3, name = "early"},
    })
    same(plan.duration, 0.7)
    same(#plan:sample(0), 1)
    same(plan:sample(0.2)[1].name, "early")
    same(plan:sample(0.2)[2].name, "late")
    same(#plan:sample(0.1 + 0.2), 1)
    same(#plan:sample(0.7), 0)
end)

test("seek rebuilds current windows without firing points", function()
    local p, log, offsets = logged({
        {at = 0, name = "shot"}, {at = 0.5, duration = 1, name = "glow"},
        {at = 1, name = "hit"}, {at = 2, name = "tail"},
    })
    p:seek(1)
    p:advance(0)
    same(log(), "glow")
    near(offsets[1], 0.5)
    p:seek(0.75)
    p:advance(0.25)
    same(log(), "glow -glow glow hit")
    p:seek(10)
    same(log(), "glow -glow glow hit -glow")
    same(p:isDone(), true)
end)

test("sync follows a paused and fast-forwarded animation clock", function()
    local p, log, offsets = logged({
        {at = 0, name = "start"}, {at = 0.1, duration = 0.2, name = "stale"},
        {at = 0.2, name = "hit"}, {at = 0.4, duration = 0.5, name = "glow"},
        {at = 1, name = "tail"},
    })
    p:sync(0)
    p:sync(0.5)
    p:sync(0.5)
    same(log(), "start hit glow")
    near(offsets[2], 0.3)
    near(offsets[3], 0.1)
    p:sync(2)
    same(log(), "start hit glow -glow tail")
    near(offsets[4], 1)
    near(p:time(), 1)
    p:sync(0)
    same(p:isDone(), true)
    same(log(), "start hit glow -glow tail")
end)

test("sync rewinds silently and re-arms only later points", function()
    local p, log = logged({
        {at = 0, name = "start"}, {at = 0.1, duration = 0.8, name = "glow"},
        {at = 0.2, name = "hit"}, {at = 0.4, name = "echo"},
    })
    p:sync(0.6)
    p:sync(0.2)
    same(log(), "start glow hit echo -glow glow")
    p:sync(0.4)
    p:cancel()
    same(log(), "start glow hit echo -glow glow echo -glow")
end)

test("invalid sync positions leave playback intact", function()
    local p, log = logged({{at = 1, name = "hit"}})
    p:sync(0.5)
    for _, t in ipairs({-1, math.huge, 0/0}) do
        fails(function() p:sync(t) end, "position")
    end
    near(p:time(), 0.5)
    p:sync(1)
    same(log(), "hit")
end)

test("players share no playback state", function()
    local plan = CueRail.compile({{at = 1, name = "ping"}})
    local n = 0
    local function hit() n += 1 end
    local a, b = plan:newPlayer(hit), plan:newPlayer(hit)
    a:cancel()
    b:advance(1)
    same(n, 1)
    same(a:time(), 0)
end)

test("cancellation unwinds in reverse order exactly once", function()
    local p, log = logged({
        {at = 0, name = "a", duration = 2}, {at = 0.5, name = "b", duration = 2},
    })
    p:advance(1)
    p:cancel()
    p:cancel()
    p:advance(3)
    p:seek(0)
    same(log(), "a b -b -a")
end)

test("invalid time input leaves the player usable", function()
    local p, log = logged({{at = 1, name = "x"}})
    fails(function() p:advance(-1) end)
    fails(function() p:advance(0/0) end)
    fails(function() p:seek(math.huge) end)
    same(p:time(), 0)
    p:advance(1)
    same(log(), "x")
end)

test("a frame signal starts at zero and detaches on finish", function()
    local clock = pulse()
    local p, log = logged({{at = 0, duration = 1, name = "x"}})
    p:bind(clock)
    same(log(), "x")
    fails(function() p:bind(clock) end)
    clock:step(1)
    clock:step(2)
    p:cancel()
    same(log(), "x -x")
    same(clock.disconnects, 1)
    fails(function() p:bind(clock) end)
end)

test("bad bound clock ticks disconnect and unwind active windows", function()
    for _, dt in ipairs({-1, math.huge, 0/0, "bad", false}) do
        local clock = pulse()
        local p, log = logged({
            {at = 0, duration = 1, name = "a"},
            {at = 0.1, duration = 1, name = "b"},
            {at = 0.5, name = "late"},
        })
        p:bind(clock)
        clock:step(0.2)
        fails(function() clock:step(dt) end, "delta")
        same(clock.disconnects, 1)
        same(p:isDone(), true)
        near(p:time(), 0.2)
        clock:step(1)
        p:cancel()
        same(log(), "a b -b -a")
        same(clock.disconnects, 1)
    end
end)

test("a missing tick reports both the clock error and a cleanup failure", function()
    local clock = pulse()
    local p = CueRail.compile({{at = 0, duration = 1, name = "light"}}):newPlayer(function()
        return function() error("light failed") end
    end)
    p:bind(clock)
    local ok, err = pcall(function() clock:step(nil) end)
    assert(not ok and string.find(err, "delta") and string.find(err, "light failed"))
    same(clock.disconnects, 1)
    same(p:isDone(), true)
end)

test("zero length plans disconnect immediately", function()
    local clock = pulse()
    local p = logged({{at = 0, name = "flash"}})
    p:bind(clock)
    same(clock.disconnects, 1)
end)

test("handler cancellation captures returned cleanup and stops dispatch", function()
    local hits, cleanups = 0, 0
    local p
    p = CueRail.compile({
        {at = 0, name = "a", duration = 1}, {at = 0, name = "b"},
    }):newPlayer(function()
        hits += 1
        p:cancel()
        return function() cleanups += 1 end
    end)
    p:advance(0)
    same(hits, 1)
    same(cleanups, 1)
    same(p:isDone(), true)
end)

test("cleanup can cancel during a seek", function()
    local n, p = 0, nil
    p = CueRail.compile({{at = 0, duration = 1, name = "a"}}):newPlayer(function()
        n += 1
        return function() p:cancel() end
    end)
    p:advance(0)
    p:seek(0.2)
    same(n, 1)
    same(p:isDone(), true)
end)

test("handler failure unwinds earlier windows and releases the clock", function()
    local clock = pulse()
    local clean = 0
    local p = CueRail.compile({
        {at = 0, duration = 1, name = "a"}, {at = 0.5, name = "b"},
    }):newPlayer(function(cue)
        if cue.name == "b" then error("handler failed") end
        return function() clean += 1 end
    end)
    p:bind(clock)
    fails(function() clock:step(0.5) end, "handler failed")
    same(clean, 1)
    same(clock.disconnects, 1)
    same(p:isDone(), true)
end)

test("one broken cleanup does not strand a sibling", function()
    local clock = pulse()
    local cleaned = 0
    local p = CueRail.compile({
        {at = 0, duration = 1, name = "a"}, {at = 0, duration = 1, name = "b"},
    }):newPlayer(function(cue)
        return function()
            cleaned += 1
            if cue.name == "b" then error("cleanup failed") end
        end
    end)
    p:bind(clock)
    fails(function() p:cancel() end, "cleanup failed")
    p:cancel()
    same(cleaned, 2)
    same(clock.disconnects, 1)
end)

test("natural cleanup failure stops later callbacks", function()
    local n = 0
    local p = CueRail.compile({
        {at = 0, duration = 1, name = "a"}, {at = 0, duration = 2, name = "b"},
    }):newPlayer(function(cue)
        return function()
            n += 1
            if cue.name == "a" then error("bad exit") end
        end
    end)
    p:advance(0)
    fails(function() p:advance(1) end, "bad exit")
    same(n, 2)
    same(p:isDone(), true)
end)

test("invalid cleanup returns stop the player", function()
    local n = 0
    local p = CueRail.compile({{at = 0, name = "x"}}):newPlayer(function()
        return function() n += 1 end
    end)
    fails(function() p:advance(0) end, "only windows")
    same(n, 1)
    local w = CueRail.compile({{at = 0, name = "x", duration = 1}}):newPlayer(function()
        return 42
    end)
    fails(function() w:advance(0) end, "window handler")
end)

test("reentrant advance fails closed", function()
    local p
    p = CueRail.compile({{at = 0, name = "x"}}):newPlayer(function() p:advance(0) end)
    fails(function() p:advance(0) end, "inside a callback")
    same(p:isDone(), true)
end)

test("fractional deltas do not accumulate rounding errors", function()
    local p, log = logged({{at = 60, name = "end"}})
    for _ = 1, 3600 do p:advance(1/60) end
    same(log(), "end")
end)

test("sample and live windows agree across irregular frame rates", function()
    local cues = {}
    for i = 1, 40 do
        cues[i] = {at = ((i * 13) % 51) / 10, duration = (i % 7 + 1) / 10, name = tostring(i)}
    end
    local plan = CueRail.compile(cues)
    for _, fps in ipairs({ 8, 24, 30, 60, 120 }) do
        local live = {}
        local player = plan:newPlayer(function(cue)
            assert(not live[cue.name])
            live[cue.name] = true
            return function()
                assert(live[cue.name])
                live[cue.name] = nil
            end
        end)
        for frame = 0, fps * 7 do
            player:advance(if frame == 0 then 0 elseif frame % 17 == 0 then 0.28 else 1 / fps)
            local expected = {}
            for _, item in ipairs(plan:sample(player:time())) do expected[item.name] = true end
            for key in pairs(expected) do assert(live[key]) end
            for key in pairs(live) do assert(expected[key]) end
            if player:isDone() then break end
        end
        assert(player:isDone() and next(live) == nil)
    end
end)

print("Passed", count, "CueRail tests")
