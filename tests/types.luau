--!strict
-- A consumer can keep an editable input list and use read-only cue snapshots.
local CueRail = require("../src/CueRail")
local cues = {{name = "Flash", at = 0, duration = 1}}
local plan = CueRail.compile(cues)
cues[1].at = 0.5
local player = plan:newPlayer(function(cue, offset)
    assert(cue.at == 0 and offset == 0)
    return nil
end)
player:sync(0)
player:cancel()

local mix: {CueRail.Cue} = {
    {name = "Pulse", at = 0},
    {name = "Glow", at = 0, duration = 1},
}
local mixed = CueRail.compile(mix)
assert(mixed:sample(0)[1].name == "Glow")
