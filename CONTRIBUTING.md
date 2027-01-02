# Developing Vector One

[Play the addon](README.md) · [Architecture](docs/design.md) · [Guidance](docs/guidance.md) · [Cockpit](docs/cockpit.md) · [Validation](docs/testing.md)

## Set up a checkout

Keep the repository outside the game directory. Automatic setup supports x86-64 Windows and Linux. Use Git and Python 3.11–3.14 with pip and venv. On Linux, substitute `python3` for `python` if needed.

```sh
git clone https://github.com/d521bb85/gmod-vector-one.git
cd gmod-vector-one
python tools/dev.py setup
python tools/dev.py check
```

[tools/dev.py](tools/dev.py) downloads StyLua 2.7.0 and Luacheck 1.2.0, verifies their SHA-256 digests and places the executables in `.tools/`. It creates `.venv/` with Lupa 2.9 for Lua 5.1 tests. The script locates that environment itself. The game loads Lua directly and has no Python dependency.

## Make a change

Start with the [module map](docs/design.md). Keep flight state, physics and request validation on the server. Keep view geometry, input and rendering on the client. A shared module can describe data or calculations needed by both realms. Register client files in [the entry point](lua/autorun/vector_one.lua) and check the load order in each realm.

Use lowercase paths under `lua/`. Keep distances in Source units until the display or report boundary. State which position, reference frame and time origin a calculation uses. When changing a network field, update its writer, reader and tests together.

```sh
python tools/dev.py format
python tools/dev.py check
python tools/dev.py package
```

| Task | Result |
| --- | --- |
| `format` | Rewrites Lua in `lua/` and `tests/` with StyLua syntax tree verification. |
| `check` | Checks formatting, runs Luacheck with [the game globals](.luacheckrc), compiles Lua, validates module paths, runs the [test suite](tests/run.lua) and resolves local documentation links. |
| `package` | Creates `dist/vector_one.zip`, tests archive integrity and checks each file against the checkout. Run `check` separately. |

[GitHub Actions](.github/workflows/ci.yml) runs setup, checks and packaging on Ubuntu for pushes and pull requests. The job also checks for changes to tracked files. The [in-game procedure](docs/testing.md) covers Source physics, Wiremod and rendering.

## Test in Garry's Mod

Enable [Wiremod](https://steamcommunity.com/sharedfiles/filedetails/?id=160250458) and use one installed copy of Vector One. Set `--game` to the inner `garrysmod` directory containing `addons/`. Replace the example path with the location of your Steam library.

```sh
python tools/dev.py install --game "D:/SteamLibrary/steamapps/common/GarrysMod/garrysmod"
```

The installer checks the code and confirms that the payload stayed unchanged during the checks. It compares bytes against `addons/vector_one/`. If an update is needed, it saves the existing installation under `dist/backups/`, replaces changed files through temporary files and verifies the result. Transfers run from the checkout to the game.

For repeated local edits, run the watcher and stop it with **Ctrl+C**.

```sh
python tools/dev.py watch --game "D:/SteamLibrary/steamapps/common/GarrysMod/garrysmod"
```

The watcher polls the addon payload every second. A failed check leaves the installation untouched and the watcher waits for another payload edit. Documentation and test-only edits require a direct `check`. Make controller changes with the vehicle parked. Reload the map after changes to module registration or startup.

| Symptom | Check |
| --- | --- |
| Setup cannot install Lupa | Check platform, Python version, pip, venv and binary wheel availability. |
| Installer rejects a directory | Verify the inner game path and keep the checkout separate. Inspect links and unrecognized files in the destination. Preserve local changes outside it before retrying. |
| Spawn command is unavailable | Check single-player Sandbox, the entry-point path, Wiremod, duplicate copies and Lua errors at map load. |
| The controller refuses a site | Check the [pilot messages](docs/pilot.md), ground footprint, headroom and the first rejected stage in the [guidance process](docs/guidance.md). |

## Prepare a contribution

- Describe the behavior and how to reproduce it. Include a focused regression test for changes to the controller, telemetry or input.
- For a flight issue, give the map, starting pose, selected site, gravity, intervention and expected result. Distinguish a rejected plan, a reference replay and a physical flight. For a display issue, include the viewport size and flight phase.
- Run the commands above and the applicable [game checks](docs/testing.md). List what was exercised and any remaining limits. Update the guide for the affected behavior.
- Keep generated packages, tools, backups, logs, raw captures and game files out of commits. Store documentation images in `docs/images/` and use relative links.

## Package a release

Build from a clean commit with passing checks. The ZIP contains `vector_one/` with `addon.json`, `LICENSE` and the Lua tree. Test extraction into a separate addons directory and verify `vector_one/lua/autorun/vector_one.lua`. Smoke-test that installation in single-player Sandbox with Wiremod.

For a public release, tag the tested commit with a semantic version and attach `dist/vector_one.zip` to the matching GitHub release. The [installation link](README.md) expects that asset name. Pushing a branch runs CI without publishing a release.

See the [Garry's Mod addon layout](https://wiki.facepunch.com/gmod/Workshop_Addon_Creation) and [Wiremod implementation](https://github.com/wiremod/wire) for engine integration.
