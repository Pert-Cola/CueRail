// Run with node tests/playground.cjs [path/to/luau]. No npm dependencies.
const assert = require("node:assert/strict");
const fs = require("node:fs");
const path = require("node:path");
const vm = require("node:vm");
const { execFileSync } = require("node:child_process");

const html = fs.readFileSync("docs/index.html", "utf8");
const source = fs.readFileSync("examples/Pulse.client.luau", "utf8");
const timing = html.split('<script id="timing">')[1].split('</script>')[0];
const { timeline, frame, presets, exportLuau } = vm.runInNewContext(timing +
    "\n({ timeline, frame, presets, exportLuau })");
assert.equal(exportLuau(source, timeline(presets.standard)), source);

// Test the exported LocalScript against the actual CueRail module. Only the
// handful of UI properties and services the example touches are simulated.
const harness = fs.readFileSync("tests/pulse.luau", "utf8");
const cases = [...Object.values(presets), [200,300,200], [3000,2000,2500], [1150,650,850]];
const file = path.join(__dirname, "generated-pulse-" + process.pid + ".luau");
for (const settings of cases) {
    const cues = timeline(settings);
    const first = cues[1][1], second = cues[3][1], end = cues[5][1];
    const jump = frame(cues, first - 10, second + 10);
    assert.equal(jump.hits, 2);
    assert.equal(jump.active[1], second);
    assert.equal(frame(cues, 0, first).hits, 1);
    assert.equal(frame(cues, first, first).hits, 0);
    assert.equal(frame(cues, first, second - 200).active, undefined);
    assert.equal(frame(cues, 0, end).active, undefined);
    const script = exportLuau(source, cues);
    const test = harness.replace("-- INSERT EXAMPLE HERE", () => script)
        .replace("-- INSERT TIMES HERE", () => 'local first, second, finish = ' +
            [first, second, end].map(t => t / 1000).join(", "));
    fs.writeFileSync(file, test, {flag: "wx"});
    try {
        execFileSync(process.argv[2] || "luau", [file], {stdio: "inherit"});
    } finally {
        fs.unlinkSync(file);
    }
}
console.log("Passed", cases.length, "playground exports");
