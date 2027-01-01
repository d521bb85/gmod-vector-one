# Vector One

A single-seat ballistic lander for Garry's Mod. Choose a point on the terrain, confirm the route and fly. Eight Wiremod thrusters handle liftoff, steering, the flip and a powered vertical landing.

![Vector One with its landing gear extended on gm_construct](docs/images/lander.jpg)

## Install

1. Enable [Wiremod](https://steamcommunity.com/sharedfiles/filedetails/?id=160250458).
2. Extract [vector_one.zip](https://github.com/d521bb85/gmod-vector-one/releases/latest/download/vector_one.zip) into `garrysmod/addons/`. Check for `addons/vector_one/lua/autorun/vector_one.lua`.
3. Start **single-player Sandbox** on a map with dry, level ground and open sky. Type `!v1` in chat, approach the capsule and press **E** to board.

## Fly

| Control | Action |
| --- | --- |
| Left click on the terrain | Request a landing point. White marks the accepted site. An amber target shows the original request when the computer finds a nearby alternative. |
| Right click on the terrain | Center the chart on the pointer. |
| **+** / **−** / crosshair | Zoom or center on the selected site. With no selection, center on the vehicle. |
| **Launch** | Confirm the white marker. The server checks clearance again at the end of the three-second countdown. |
| **Cancel** | Stop the countdown and return to the selected route. |
| **Left Alt** + mouse | Look around the cabin. Release to use the console. |
| **Next Flight** | Close the landing report and plan another flight. |
| **E** after landing | Exit. Use `!v1` to replace the vehicle or `vone_remove` in the console to remove it. |

![Cockpit view with the flight profile and windscreen instruments](docs/images/cockpit.jpg)

The autopilot flies the entire route. The windscreen marks the destination only while it is in sight. During approach the console switches to a top-down view of the landing error, including when the site is directly below you. The target can move if the original spot becomes blocked.

For **Site changed**, check the white marker and confirm again. For **Low ceiling**, go outside and use `!v1`. For **No clear arc**, try a closer point or another direction. The planner needs room for one continuous arc. A hardware fault can cut power.

[How it works](docs/design.md) · [Flight tests](docs/testing.md) · [Development](CONTRIBUTING.md) · [MIT license](LICENSE)
