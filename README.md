# Vector One

A single-seat lander for Garry's Mod. Choose a landing site on the cockpit map. Eight Wiremod thrusters turn the vehicle during liftoff, fly a ballistic arc and brake for a vertical landing.

![Vector One on gm_construct with the landing gear folded and all four main engines firing](docs/images/ascent.jpg)

## Install

1. Enable [Wiremod](https://steamcommunity.com/sharedfiles/filedetails/?id=160250458).
2. Extract [vector_one.zip](https://github.com/d521bb85/gmod-vector-one/releases/latest/download/vector_one.zip) into `garrysmod/addons/`. Check for `addons/vector_one/lua/autorun/vector_one.lua`.
3. Start **single-player Sandbox** on any map and find a dry, level area. Leave room overhead for the flight.

## Fly

| Control | Action |
| --- | --- |
| `!v1` in chat | Spawn or replace the lander near your position. |
| **E** | Board near the capsule or exit after landing. |
| **Left display** | Click the map to select a landing site. The white marker shows the accepted site. An amber cross marks a displaced request. |
| **Right click** | Center the map on the pointer. |
| **Map buttons** | Switch terrain view, center on vehicle, zoom out or zoom in. |
| **LAUNCH** on the right display | Start the three-second countdown. If the panel says **SITE CHANGED**, check the new marker and confirm again. |
| **HUD ON / OFF** | Toggle the windscreen instruments. |
| **Left Alt** + mouse | Look around the cabin. Release to use the displays. |

![Pilot view during liftoff with the map on the left, flight progress on the right and telemetry on the windscreen](docs/images/cockpit.jpg)

The map opens centered on the lander. A hangar may have enough room to park but too little clearance for flight. For **LOW CEILING**, move outside and use `!v1` again. For **NO CLEAR ARC**, try a closer destination or a different direction.

The autopilot can divert around an occupied landing site. Wait for **LAUNCH** to return before planning another flight. Use `vone_remove` in the console while outside an idle or faulted vehicle.

[Flight control and rendering](docs/design.md) · [Development and tests](CONTRIBUTING.md) · [MIT license](LICENSE)
