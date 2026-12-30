# Contributing to CueRail

For a timing bug, include the smallest cue list that reproduces it, the ordered calls to advance, sync or seek, and the expected and actual callback order. For Studio issues include the Studio version, client or server context and the exact error. Use a blank place and synthetic examples. Leave private assets, credentials and production data out of reports.

## Check a change

1. Edit the Luau source and add a focused case to `tests/run.luau`. Use explicit deltas so the test works without a real clock.
2. Run `luau tests/run.luau`. Check behavior with a long frame and interrupted playback.
3. Regenerate the Studio artifacts and browser example with `python3 tools/build.py`. Check them with `python3 tools/build.py --check`. Commit source and regenerated files together. Run the [development checks](README.md#development) including strict analysis and exported script tests.
4. For Studio-facing changes, play the demo. Check that the charge ends before the first pulse at 1.2 seconds, glow turns off at 1.8 seconds and the count reaches two at 2.0 seconds. Test pause, manual advance, restart and close. State which checks you ran in the pull request.

For a first contribution, try an effect on a blank baseplate or describe an uncertain step in the install guide. A timing bug is easiest to fix with a small failing test. [Share feedback](https://github.com/Pert-Cola/CueRail/issues/new?template=feedback.yml) without uploading a project.

Keep the runtime usable as one ModuleScript. Explain any observable changes to ordering, timing or cleanup in the README. Contributions are licensed under the repository's MIT license.
