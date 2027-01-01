# Development

Keep the checkout outside the game directory. Use 64-bit Windows or Linux on x86-64, Python 3.11–3.14 with pip and venv, and Git. The addon itself has no Python dependency.

```sh
git clone https://github.com/d521bb85/gmod-vector-one.git
cd gmod-vector-one
python tools/dev.py setup
python tools/dev.py check
```

On Linux, use `python3` if needed. Setup downloads StyLua 2.7.0 and Luacheck 1.2.0 into `.tools/`, verifies the release files against SHA-256 digests and creates a project-local `.venv/` with Lupa 2.9. No global Lua installation is required.

| Command | Result |
| --- | --- |
| `python tools/dev.py format` | Format production and test Lua with StyLua's syntax tree verification. |
| `python tools/dev.py check` | Check formatting, lint against the Garry's Mod globals, compile Lua 5.1 chunks, run the tests and verify local documentation links. |
| `python tools/dev.py package` | Write and read back `dist/vector_one.zip` with the addon manifest, Lua and MIT license. |
| `python tools/dev.py install --game "<path-to-garrysmod>"` | Run checks, back up an existing installation under `dist/backups/` and copy changed files to `addons/vector_one/`. |
| `python tools/dev.py watch --game "<path-to-garrysmod>"` | Repeat checked installation on edits until Ctrl+C. Changes flow from checkout to game only. |

Use the inner `garrysmod` directory that contains `addons`. The installer refuses links and unrecognized files in the destination. Keep one installed copy. Reload the map after adding modules or changing startup logic. Avoid refreshing a live controller during flight.

## Checks before a pull request

1. Run `format`, `check` and `package`. GitHub Actions also checks pushes and pull requests on Linux.
2. Run a single-player Sandbox session with Wiremod enabled. Try `gm_construct`, the low ground on `gm_flatgrass`, and a Workshop map with uneven terrain. Spawn with `!v1`, board with **E**, select a level site and launch. Try a short hop, a turn close to 180 degrees and a change of elevation.
3. Check that the gear retracts before pitch-over and that the vehicle takes off without a hover. Verify the markers advance through touchdown once and a second launch resets them.
4. Check the hatch from the side. Reverse the motion halfway through travel. Look for intersections at the seal, handle and rear jet fairing. Use Left Alt to inspect the footwell. Inspect the left wall mount and check the bezel alignment. Try zoom, centering and right-click panning. Select a site near each edge of the chart. Test Cancel, rapid clicks and a second countdown. Check that the three indicators clear and then complete in order. Verify that the arm retracts during liftoff and returns for the report. Try Next Flight and inspect the new terrain chart.
5. Test an obstructed destination and a course disturbance. Check the site marker, recovery message and timeline. Verify the marker disappears behind a roof, below the sill and outside the view. Check the console still shows the landing offset. Block the site during countdown and verify that the launch stops. Repeat in coast and check the new touchdown point. Look away from the screen and back while the craft is recovering.
6. Exit and use `vone_remove`. Check that the seat, invisible physics parts, jets and foot plates disappear. Test map cleanup.

For diagnostics set `vone_log 1` in the console. Flight events go to `garrysmod/data/vectorone/flight.txt`. Set `vone_log 0` to stop recording. Leave logs, captures, game files and generated packages out of commits.

The [Lua tests](tests/run.lua) substitute a flat map and small engine stubs. They exercise startup, assembly rollback, planning, countdown checks, map bounds, terrain queries, ceiling limits and the trajectory solver. [Timeline tests](tests/timeline.lua) cover five frame rates, stale samples, missing updates, skipped events, faults and consecutive launches. [Cockpit tests](tests/cockpit.lua) run the client input and drawing hooks with a simulated camera. [In-game testing](docs/testing.md) covers what these stubs cannot reproduce, including constraint compliance, Wiremod thrust, live rendering and moving obstacles.

## Release

Build from a clean, passing commit. Test the extracted ZIP and verify that `vector_one/lua/autorun/vector_one.lua` is present. Tag the commit with a semantic version and attach `dist/vector_one.zip` to the corresponding GitHub release. The README uses that exact asset name.

See [Facepunch's addon layout](https://wiki.facepunch.com/gmod/Workshop_Addon_Creation) and the [Wiremod source](https://github.com/wiremod/wire) for engine integration details.
