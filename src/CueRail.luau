--!strict
-- CueRail | MIT
-- Times are seconds. A point has no duration. A window is [at, at + duration).
local CueRail = {}

export type Cue = { read name: string, read at: number, read duration: number? }
export type Cleanup = () -> ()
export type Handler = (cue: Cue, offset: number) -> Cleanup?
export type Player = {
    read advance: (self: Player, delta: number) -> (),
    read sync: (self: Player, position: number) -> (),
    read seek: (self: Player, position: number) -> (),
    read bind: (self: Player, signal: any) -> (),
    read cancel: (self: Player) -> (),
    read isDone: (self: Player) -> boolean,
    read time: (self: Player) -> number,
}
export type Plan = {
    read duration: number,
    read sample: (self: Plan, position: number) -> {Cue},
    read newPlayer: (self: Plan, handler: Handler) -> Player,
}

type MoveMode = "forward" | "seek" | "tick"
type Edge = { time: number, index: number, closing: boolean }
type Active = { index: number, cleanup: Cleanup }
type Schedule = { cues: {Cue}, ends: {number}, edges: {Edge}, duration: number }

local function seconds(n: number, label: string): number
    assert(type(n) == "number" and n >= 0 and n < math.huge, label .. " must be finite and nonnegative")
    return n
end

-- Round boundaries, never the running sum of frame deltas.
local function boundary(n: number): number
    local scaled = n * 1000000
    if scaled >= 2 ^ 53 then
        return n
    end
    return math.round(scaled) / 1000000
end

local function earlier(a: Edge, b: Edge): boolean
    if a.time ~= b.time then
        return a.time < b.time
    end
    if a.closing ~= b.closing then
        return a.closing
    end
    return a.index < b.index
end

-- Count raw entries so a custom iterator cannot disguise a sparse input.
local function countCues(input: any): number
    assert(type(input) == "table", "expected an array of cues")
    local count = 0
    for key in pairs(input) do
        assert(type(key) == "number" and key >= 1 and key % 1 == 0, "expected positive integer keys")
        count += 1
    end
    assert(count > 0, "expected at least one cue")
    return count
end

local function makeSchedule(input: {read [number]: Cue}): Schedule
    local count = countCues(input)
    local cues: {Cue} = {}
    local ends: {number} = {}
    local edges: {Edge} = {}
    for i = 1, count do
        local item = input[i]
        assert(type(item) == "table", "expected a dense array of cues")
        assert(type(item.name) == "string" and string.find(item.name, "%S"), "cue name is required")
        local at = boundary(seconds(item.at, "at"))
        local width = item.duration
        table.insert(edges, { time = at, index = i, closing = false })
        if width ~= nil then
            width = boundary(seconds(width, "duration"))
            local finish = boundary(seconds(at + width, "window end"))
            assert(finish > at, "duration must produce a positive window")
            ends[i] = finish
            table.insert(edges, { time = finish, index = i, closing = true })
        end
        local cue: Cue = { name = item.name, at = at, duration = width }
        cues[i] = table.freeze(cue)
    end
    table.sort(edges, earlier)
    return { cues = cues, ends = ends, edges = edges, duration = edges[#edges].time }
end

local function makePlayer(schedule: Schedule, handler: Handler): Player
    assert(type(handler) == "function", "expected a cue handler")
    local position, cursor = 0, 1
    local busy, done = false, false
    local connection: any = nil
    local active: {Active} = {}

    -- An error in one cleanup must not strand the other effects.
    local function drain()
        local firstError: string? = nil
        for i = #active, 1, -1 do
            local item = active[i]
            table.remove(active, i)
            local ok, err = pcall(item.cleanup)
            if not ok and firstError == nil then
                firstError = tostring(err)
            end
        end
        if firstError ~= nil then
            error(firstError, 0)
        end
    end

    local function finish()
        done = true
        local old = connection
        connection = nil
        local ok, err = pcall(function()
            if old then
                old:Disconnect()
            end
        end)
        drain()
        if not ok then
            error(err, 0)
        end
    end

    local function close(index: number)
        for i = #active, 1, -1 do
            local item = active[i]
            if item.index == index then
                table.remove(active, i)
                item.cleanup()
                return
            end
        end
    end

    local function visit(value: number, mode: MoveMode)
        -- Validate signal ticks inside move's protected call so a broken clock
        -- cannot keep firing errors with effects still active.
        local target = if mode == "tick" then position + seconds(value, "delta") else value
        local seeking = mode == "seek"
        if seeking then
            drain()
            cursor = 1
        end
        position = math.min(target, schedule.duration)
        local now = boundary(target)
        local edges = schedule.edges
        while not done and cursor <= #edges and edges[cursor].time <= now do
            local edge = edges[cursor]
            cursor += 1
            local index = edge.index
            local cue = schedule.cues[index]
            if edge.closing then
                close(index)
            elseif cue.duration then
                -- A window entirely inside a dropped frame must never flash.
                if now < schedule.ends[index] then
                    local cleanup = handler(cue, now - cue.at)
                    if cleanup ~= nil then
                        assert(type(cleanup) == "function", "window handler must return a function or nil")
                        table.insert(active, { index = index, cleanup = cleanup })
                    end
                end
            elseif not seeking then
                local result = handler(cue, now - cue.at)
                if type(result) == "function" then
                    result()
                    error("only windows may return a cleanup", 0)
                end
                assert(result == nil, "point handler must return nil")
            end
        end
        if cursor > #edges then
            position = schedule.duration
            done = true
        end
    end

    local function move(value: number, mode: MoveMode)
        assert(not busy, "cannot move a player inside a callback")
        busy = true
        local ok, err = pcall(visit, value, mode)
        busy = false
        if not ok then
            local cleaned, cleanupError = pcall(finish)
            if not cleaned then
                error(tostring(err) .. " (cleanup failed: " .. tostring(cleanupError) .. ")", 0)
            end
            error(err, 0)
        elseif done then
            finish()
        end
    end

    local function advance(_self: Player, delta: number)
        if not done then
            move(position + seconds(delta, "delta"), "forward")
        end
    end

    -- Follow an absolute clock. Only a rewind should silently rebuild windows.
    local function sync(_self: Player, target: number)
        if not done then
            seconds(target, "position")
            move(target, if target < position then "seek" else "forward")
        end
    end

    local function seek(_self: Player, target: number)
        if not done then
            move(seconds(target, "position"), "seek")
        end
    end

    local function cancel(_self: Player)
        if not done then
            done = true
            -- A handler may cancel before returning its cleanup.
            if not busy then
                finish()
            end
        end
    end

    local function bind(self: Player, signal: any)
        assert(not busy and not done and not connection, "player cannot be bound now")
        local connect = signal and signal.Connect
        assert(type(connect) == "function", "expected a delta-time signal")
        connection = signal:Connect(function(dt: number)
            if not done then
                move(dt, "tick")
            end
        end)
        advance(self, 0)
    end

    local player: Player = {
        advance = advance, sync = sync, seek = seek, cancel = cancel, bind = bind,
        isDone = function(_self: Player): boolean return done end,
        time = function(_self: Player): number return position end,
    }
    return table.freeze(player)
end

function CueRail.compile(input: {read [number]: Cue}): Plan
    local schedule = makeSchedule(input)
    local function sample(_self: Plan, position: number): {Cue}
        local now = boundary(seconds(position, "position"))
        local result: {Cue} = {}
        for _, edge in ipairs(schedule.edges) do
            if edge.time > now then
                break
            end
            local cue = schedule.cues[edge.index]
            if not edge.closing and cue.duration and now < schedule.ends[edge.index] then
                table.insert(result, cue)
            end
        end
        return result
    end
    local plan: Plan = {
        duration = schedule.duration,
        sample = sample,
        newPlayer = function(_self: Plan, handler: Handler): Player
            return makePlayer(schedule, handler)
        end,
    }
    return table.freeze(plan)
end

return table.freeze(CueRail)
