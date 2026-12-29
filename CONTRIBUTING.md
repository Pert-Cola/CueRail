# Contributing to CueRail

For a timing bug, include the smallest cue list that reproduces it, the ordered calls to advance or seek, and the expected and actual callback order. For Studio issues include the Studio version, client or server context and the exact error. Use a blank place and synthetic examples. Leave private assets, credentials and production data out of reports.

## Check a change

1. Edit the Luau source and add a focused case to `tests/run.luau`. Use explicit deltas so the test works without a real clock.
2. Run `luau tests/run.luau`. Check behavior with a long frame and interrupted playback.
3. Regenerate the Studio artifacts with `python3 tools/build.py`. Check them with `python3 tools/build.py --check`. Commit source and regenerated files together.
4. For Studio-facing changes, play the demo. Check that the charge ends before the first pulse at 1.2 seconds, glow turns off at 1.8 seconds and the count reaches two at 2.0 seconds. Test pause, manual advance, restart and close. State which checks you ran in the pull request.

Keep the runtime usable as one ModuleScript. Explain any observable changes to ordering, timing or cleanup in the README. Contributions are licensed under the repository's MIT license.
