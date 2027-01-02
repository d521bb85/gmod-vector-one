# Vector One

Vector One is a single-seat autonomous lander for **Garry's Mod, single-player Sandbox**. Pick a point on the terrain, review the landing site and press **Launch**. The capsule turns toward the destination, flies the route and lands upright on four folding legs that adjust independently to the terrain.

![Vector One standing on its landing legs](docs/images/lander.jpg)

## Install

Enable [Wiremod](https://steamcommunity.com/sharedfiles/filedetails/?id=160250458). It supplies the eight thrusters. The cabin, flight computer, instruments and cameras come with Vector One.

Choose one installation method.

| Build | Installation |
| --- | --- |
| [Source from this branch](https://github.com/d521bb85/gmod-vector-one/archive/refs/heads/main.zip) | Extract the archive. Create `garrysmod/addons/vector_one/` and copy `lua/`, `addon.json` and `LICENSE` from the extracted project into it. |
| [Packaged release](https://github.com/d521bb85/gmod-vector-one/releases/latest/download/vector_one.zip) | Extract `vector_one.zip` into `garrysmod/addons/`. The archive includes the `vector_one` folder. Features depend on the release tag. |

Keep a single copy. Check that `garrysmod/addons/vector_one/lua/autorun/vector_one.lua` exists. Start a single-player Sandbox session or reload the map.

## First flight

1. Stand on open, dry ground and face the area where you want the capsule. Type `!v1` in chat or run `vone_spawn` in the console.
2. Walk up to the cabin, look at it and press **E**.
3. On the left side of the console, drag the chart to pan and use the wheel to zoom. Click a dry destination. Smooth slopes up to 12° are eligible. The **white ring** marks where the autopilot plans to land. An amber mark shows a displaced request.
4. Press **Launch**. You can **Cancel** during the three-second countdown. After liftoff the computer controls the entire flight.
5. Wait for **Landed**. Press **Next Flight** to plan another trip or **E** to leave. Run `vone_remove` from outside to remove the parked craft.

![Pilot view over Big City with the flight profile and three cameras on the central console](docs/images/cockpit-cameras.png)

The wide console rises from the floor for planning and the landing report. In flight it moves down and away to open the view through the windscreen. During flight the header shows which main engines and maneuvering jets are firing. Three live views on the right look along the nose, down past the engines and out over the starboard landing leg. Hold **Left Alt** and move the mouse to look around.

The lander surveys the active map. It needs room to climb, a clear route and a footprint large enough for all four feet. It checks the ground under each shoe and slows the final descent on steeper slopes. Steps, rocks, gaps, water or obstructions can cause it to select a nearby site or decline the flight. No landing pad or map configuration is required.

## Guides

| If you want to… | Read |
| --- | --- |
| Use the instruments, interpret warnings or retry a flight | [Pilot guide](docs/pilot.md) |
| Trace a request from the cockpit to the physics simulation | [System architecture](docs/design.md) |
| Understand trajectories, thrust, recovery and touchdown | [Flight guidance](docs/guidance.md) |
| Work on the map, telemetry, cameras and cabin | [Cockpit and rendering](docs/cockpit.md) |
| Reproduce checks or interpret flight data | [Validation](docs/testing.md) |
| Build, install or contribute code | [Development](CONTRIBUTING.md) |

[MIT license](LICENSE)
