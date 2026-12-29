# CueRail

A small Luau toolkit for timing effects in Roblox. Schedule a particle burst at a point in time, keep a light on for a window, or scrub a preview without replaying every sound.

![The 3.2 second demo with a charge window, two pulses and two glow windows](docs/timeline.svg)

**[Module](dist/CueRail.rbxmx) · [Playable demo](dist/CueRailDemo.rbxlx) · [Luau source](src/CueRail.luau) · [MIT license](LICENSE)**

## Try it in Studio

1. Open the [demo file](dist/CueRailDemo.rbxlx) on GitHub, choose **Download raw file**, and open the saved place in Roblox Studio.
2. Press **Play**. The orange counter should reach two at 2.0 seconds.
3. Press **Restart**, then **+500 ms**. Each jump pauses the clock and advances half a second. Watch the counter change as you cross each diamond. **Replay** starts a fresh player.

The demo is a separate place. You can also inspect its [LocalScript](examples/Preview.client.luau). The library itself starts no scripts, creates no instances, and makes no network requests.

## Install

Download [CueRail.rbxmx](dist/CueRail.rbxmx) and insert it into **ReplicatedStorage** in Studio. Alternatively, copy [the source](src/CueRail.luau) into a ModuleScript named `CueRail`. For Rojo projects, map `src/CueRail.luau` to that name. There are no runtime dependencies.

## Make a light blink

Put a normal Script inside a Part with a PointLight. The light will turn on twice, then return to its original state. A point between the two flashes prints once.

```luau
local CueRail = require(game:GetService("ReplicatedStorage"):WaitForChild("CueRail"))
local light = script.Parent:WaitForChild("PointLight")

local blink = CueRail.compile({
    { name = "Light", at = 0, duration = 0.4 },
    { name = "Beat", at = 0.5 },
    { name = "Light", at = 0.6, duration = 0.4 },
})

local player = blink:newPlayer(function(cue, offset)
    if cue.name == "Beat" then
        print("Beat", offset)
        return nil
    end

    local previous = light.Enabled
    light.Enabled = true
    return function()
        light.Enabled = previous
    end
end)

player:bind(game:GetService("RunService").Heartbeat)
```

Set the PointLight's **Enabled** property to false before running for a visible blink. Call `player:cancel()` if the effect is interrupted. Compile a plan once and create a fresh player per playback. For overlapping effects on the same property, give each effect its own instance or share a reference counter.

## Choose a clock

- **Live playback** uses `player:bind(RunService.Heartbeat)`. It runs time zero immediately, then advances on each frame and disconnects on completion, cancellation or callback failure.
- **Manual playback** uses `player:advance(0)` to start, then `player:advance(dt)` with elapsed seconds. To pause, stop supplying deltas. For half speed, supply `dt * 0.5`. Use one clock per player.
- **Preview** uses `plan:sample(t)` to inspect active windows without running callbacks. Use `player:seek(t)` to rebuild visible effects at a new position, silently skipping point cues through that time.

For example, to follow an already playing, forward-only, non-looping animation, drive a fresh player from its position. Call the returned function if the owning effect is removed.

```luau
local RunService = game:GetService("RunService")

local function follow(track, player)
    local step, stopped
    local function stop()
        if step then step:Disconnect() end
        if stopped then stopped:Disconnect() end
        player:cancel()
    end
    local function sync()
        local t = track.TimePosition
        if t < player:time() then
            player:seek(t)
        else
            player:advance(t - player:time())
        end
    end
    local function update()
        local ok, err = pcall(sync)
        if not ok or player:isDone() then stop() end
        if not ok then error(err, 0) end
    end
    step = RunService.Heartbeat:Connect(update)
    stopped = track.Stopped:Connect(stop)
    update()
    return stop
end
```

If you attach mid-animation and want to skip earlier points, call `player:seek(track.TimePosition)` before `follow`. For a loop, create a fresh player on each wrap. Use server-side timing for authoritative game rules.

## Playback rules

| Operation | Behavior |
| --- | --- |
| `CueRail.compile(cues)` | Takes a nonempty array. Each cue has a nonblank `name`, a nonnegative `at` and an optional positive `duration` in seconds. The plan snapshots these three fields. |
| `plan.duration` | Time of the last point or window end. |
| `plan:sample(t)` | Returns a new array of active, frozen cue records in start order. Start is inclusive and end is exclusive. |
| `plan:newPlayer(handler)` | Returns an idle player at zero. Handler receives the cue and elapsed seconds since its scheduled start. |
| `player:advance(dt)` | Processes the crossed edges in time order. Points fire once even across a dropped frame. A window that has already ended is skipped. |
| `player:seek(t)` | Closes active windows in reverse start order, then opens windows covering the target. Rewinding re-arms later points. |
| `player:cancel()` | Stops playback and runs remaining cleanups in reverse start order, once. Safe inside a handler. |
| `player:time()`, `player:isDone()` | Read the elapsed time and terminal state. Finished and cancelled players ignore advances and seeks. |

At a shared timestamp, windows close before new events. Ties within each group follow declaration order. Names can repeat. Times must be finite. Boundaries are rounded to the nearest microsecond and deltas accumulate without per-frame rounding. A late point receives its full lateness even when playback time is capped at the end of the plan.

**Handlers run synchronously.** Return a cleanup function or `nil` for a window. Return `nil` for a point. Avoid yielding and recursive playback calls. When a handler fails, the player disconnects, attempts all registered cleanups and propagates the error. A handler that fails before returning its cleanup is responsible for anything it already created.

## Development

Run `luau tests/run.luau` with the [Luau CLI](https://github.com/luau-lang/luau/releases). Rebuild both Studio files with `python3 tools/build.py` using Python 3.9 or later. Run `python3 tools/build.py --check` to verify them. The generated place includes only a spawn pad, the library and the preview script in their respective containers.

See [contributing](CONTRIBUTING.md) for reproduction steps and review checks.
