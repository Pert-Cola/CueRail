# CueRail

**Time Roblox VFX with one Luau ModuleScript.** Keep an effect in sync with an animation, catch a burst that lands inside a dropped frame and turn off a glow when playback stops.

[![Tests](https://github.com/Pert-Cola/CueRail/actions/workflows/test.yml/badge.svg)](https://github.com/Pert-Cola/CueRail/actions/workflows/test.yml)

**[Try it in your browser](https://pert-cola.github.io/CueRail/) · [Download the module](https://github.com/Pert-Cola/CueRail/raw/refs/heads/main/dist/CueRail.rbxmx) · [Download the Studio demo](https://github.com/Pert-Cola/CueRail/raw/refs/heads/main/dist/CueRailDemo.rbxlx) · [View source](src/CueRail.luau) · [MIT license](LICENSE)**

## Try a dropped frame

![The 3.2 second demo with a charge window, two pulses and two glow windows](docs/timeline.svg)

Open the [playground](https://pert-cola.github.io/CueRail/) and choose **Test a dropped frame**. The clock jumps from 1.19 to 2.01 seconds. Both pulses fire, the first glow has already expired and the second is on. Change the sliders and choose **Export Luau** for a LocalScript you can run in Studio.

The browser simulates this example. The [exported HUD](examples/Pulse.client.luau) runs the actual Luau module. Share a preset with **Copy link** or [save the playground for offline use](https://github.com/Pert-Cola/CueRail/raw/refs/heads/main/docs/index.html). No uploaded assets or extra packages are required.

## Try it in Studio

1. Open the [demo file](dist/CueRailDemo.rbxlx) on GitHub, choose **Download raw file**, and open the saved place in Roblox Studio.
2. Press **Play**. The orange counter should reach two at 2.0 seconds.
3. Press **Restart**, then **+500 ms**. Each jump pauses the clock and advances half a second. Watch the counter change as you cross each orange marker. **Replay** starts a fresh player.

The demo is a separate place. You can also inspect its [LocalScript](examples/Preview.client.luau). The library itself starts no scripts, creates no instances, and makes no network requests.

## Install

Download [CueRail.rbxmx](dist/CueRail.rbxmx) and insert it into **ReplicatedStorage** in Studio. Alternatively, copy [the source](src/CueRail.luau) into a ModuleScript named `CueRail`. For Rojo projects, map `src/CueRail.luau` to that name. There are no runtime dependencies.

### Install with pesde

For a project already [configured for Roblox in pesde](https://docs.pesde.dev/guides/roblox/), add this line under `[dependencies]` in `pesde.toml` and run `pesde install`. This [Git dependency](https://docs.pesde.dev/guides/dependencies/#git-dependencies) pins the first release.

```toml
CueRail = { repo = "Pert-Cola/CueRail", rev = "v0.1.0" }
```

If your sync tool maps `roblox_packages` to `ReplicatedStorage.Packages`, use `require(game:GetService("ReplicatedStorage").Packages.CueRail)` in place of the first line in the example below. The playground export assumes the standalone installation.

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
- **Animation playback** uses `player:sync(track.TimePosition)`. It advances to an absolute time, skips past points on a rewind and resumes firing as the track moves forward.
- **Preview** uses `plan:sample(t)` to inspect active windows without running callbacks. Use `player:seek(t)` to rebuild visible effects at a new position, silently skipping point cues through that time.

To follow a playing, non-looping AnimationTrack, drive a fresh player from its position. Call the returned function if the owning effect is removed.

```luau
local RunService = game:GetService("RunService")

local function follow(track, player)
    local step, stopped
    local function stop()
        if step then step:Disconnect() end
        if stopped then stopped:Disconnect() end
        player:cancel()
    end
    local function update()
        local ok, err = pcall(function() player:sync(track.TimePosition) end)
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

### Choosing a signal for `player:bind`

Use a signal whose **first argument is seconds since the previous frame**. [RunService.Heartbeat](https://create.roblox.com/docs/reference/engine/classes/RunService#Heartbeat) works directly. Passing `RunService.Stepped` can finish the whole effect in one frame because its first argument is elapsed simulation time. For a clock that reports absolute seconds, use `player:sync(t)` instead.

On current main, a missing, nonnumeric, negative or nonfinite delta from a bound signal stops playback, disconnects the signal and runs outstanding cleanups before reporting the error. A bad manual `advance(dt)` still leaves the player usable. The pinned v0.1.0 release requires calling `cancel()` yourself after a bad signal tick.

## Playback rules

| Operation | Behavior |
| --- | --- |
| `CueRail.compile(cues)` | Takes a nonempty array. Each cue has a nonblank `name`, a nonnegative `at` and an optional positive `duration` in seconds. The plan snapshots these three fields. |
| `plan.duration` | Time of the last point or window end. |
| `plan:sample(t)` | Returns a new array of active, frozen cue records in start order. Start is inclusive and end is exclusive. |
| `plan:newPlayer(handler)` | Returns an idle player at zero. Handler receives the cue and elapsed seconds since its scheduled start. |
| `player:advance(dt)` | Processes the crossed edges in time order. Points fire once even across a dropped frame. A window that has already ended is skipped. |
| `player:sync(t)` | Follows an absolute clock. At equal times points never repeat. A lower time behaves like a seek. |
| `player:seek(t)` | Closes active windows in reverse start order, then opens windows covering the target. Rewinding re-arms later points. |
| `player:cancel()` | Stops playback and runs remaining cleanups in reverse start order, once. Safe inside a handler. |
| `player:time()`, `player:isDone()` | Read the elapsed time and terminal state. Finished and cancelled players ignore advances and seeks. |

At a shared timestamp, windows close before new events. Ties within each group follow declaration order. Names can repeat. Times must be finite. Boundaries are rounded to the nearest microsecond and deltas accumulate without per-frame rounding. A late point receives its full lateness even when playback time is capped at the end of the plan.

**Handlers run synchronously.** Return a cleanup function or `nil` for a window. Return `nil` for a point. Avoid yielding and recursive playback calls. When a handler fails, the player disconnects, attempts all registered cleanups and propagates the error. A handler that fails before returning its cleanup is responsible for anything it already created.

For strict Luau, annotate a reusable mixed list as `local cues: {CueRail.Cue} = { ... }`. The plan, player and cue snapshots are read-only. You can still edit the original input and compile a new plan.

## Feedback

[Report a bug](https://github.com/Pert-Cola/CueRail/issues/new?template=timing.yml) or [share a use case](https://github.com/Pert-Cola/CueRail/issues/new?template=feedback.yml). A short description of the effect you tried and the first thing that got in your way is enough. Keep private game files out of public issues.

## Development

Use the [Luau CLI](https://github.com/luau-lang/luau/releases), Python 3.9+ and Node.js 20+. Run from the repository root.

```sh
python3 tools/build.py --check
luau-analyze src/CueRail.luau tests/types.luau
luau tests/types.luau
luau tests/run.luau
node tests/playground.cjs
```

Rebuild both Studio files and refresh the embedded LocalScript with `python3 tools/build.py`. The playground is a self-contained HTML file. The export tests run six sets of timings against the real Luau library with simulated Studio services.

See [contributing](CONTRIBUTING.md) for reproduction steps and review checks.
