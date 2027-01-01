# How Vector One flies

Vector One runs in single-player Sandbox. It reads the current map at runtime. The server simulates one craft. The client draws its cabin, instruments and exhaust.

## Runtime dependencies

| Component | Role |
| --- | --- |
| Garry's Mod | Source physics, Hunter collision models, the Nova seat, constraints, brush traces, materials and rendering. |
| [Wiremod](https://github.com/wiremod/wire) | Eight `gmod_wire_thruster` entities. The controller drives input `A` directly from server Lua. |

No Expression 2 chip, Starfall processor, duplication tool, prop pack, external service or separate map download is required. Models and materials are referenced by their in-game paths. The repository contains the addon code and screenshots, with no bundled game or Wiremod assets.

## Code map

| File | Realm | Responsibility |
| --- | --- | --- |
| [vector_one.lua](../lua/autorun/vector_one.lua) | Both | Single-player and Sandbox checks, client distribution and startup order. |
| [terrain.lua](../lua/vectorone/terrain.lua) | Both | World bounds, sky and ceiling probes, terrain survey and candidate apex heights. |
| [flight.lua](../lua/vectorone/flight.lua) | Server | Part ownership, seat, collision tests, state transitions, feedback control and telemetry. |
| [trajectory.lua](../lua/vectorone/trajectory.lua) | Server | Climb, yaw schedule, reference trajectory and attitude. |
| [flightdata.lua](../lua/vectorone/flightdata.lua) | Both | Encode, cache and decode the planned profile and landing report. |
| [timeline.lua](../lua/vectorone/timeline.lua) | Both | Flight snapshots, monotonic display state and marker interpolation. |
| [structure.lua](../lua/vectorone/structure.lua) | Client | Procedural hull, glazing, landing struts, shadows and exhaust. |
| [cockpit.lua](../lua/vectorone/cockpit.lua) | Client | Seat camera, pointer projection, terrain survey, instruments and flight events. |

## Map support

No map list or per-map configuration is required. The server and client read the bounds of the world model and keep queries inside the Source coordinate range. The bounds can include a separate 3D skybox, so an upward trace from the craft locates the ceiling of its actual airspace. Both the chart and the landing search trace down from that layer. If the sky steps down, they try the lower ceiling from the elevation of the vehicle.

The spawn search starts 240 units ahead of the player. It expands over nearby points on the player's level, checking room for the cabin and the landing feet. A coarse survey frames the local terrain across the display and keeps the vehicle inside the crop. Zoom and pan limits come from the map bounds. The chart fits the new surroundings when the pilot dismisses the landing report.

Water, steep slopes and cramped rooms can leave no suitable spawn point. A parked craft still needs space for a climb, a turn and a landing. The planner needs one continuous arc, so long crossings and routes through tunnels or around buildings can fail. The overhead view selects one surface per map coordinate. It cannot select a specific floor of a building.

[Flight tests](testing.md) cover eight maps, including stepped terrain, rooftops and below-zero elevations.

![Terrain chart on gm_construct with an adjusted destination and a 12.8 m shift](images/map.jpg)

## From a click to a route

A 1008 × 492 console sits on a two-link arm on the left cabin pillar, angled 10 degrees toward the pilot. The bezel opening and the 3D2D surface share the same origin and axes. The client projects all four corners, corrects the horizontal coordinate for depth and interpolates between the upper and lower edges. The chart converts its local pixels to world X and Y. North is positive Y. The compass converts Source yaw to a clockwise heading with `(90 - yaw) % 360`.

The terrain chart covers the upper 1008 × 408 pixels. The controls occupy the remaining 84 pixels. A 63 × 26 preview precedes a 252 × 102 survey in a cached 1024 × 512 texture. Each render pass checks a 1.6 ms time budget between rows and processes at most eight rows. The last row, the initial framing pass and driver work can take it over budget. Height, surface normal, material and water contents determine the colors. The survey stops once the chart is complete. Cancellation keeps its position and scale.

The server checks clearance independently.

1. The client sends two signed 16-bit integers in `VOne.Pick`. Only the seated owner of a ready craft can submit a request. The server rejects coordinates outside the map bounds and clears the previous selection. Picks within 150 ms coalesce to the latest point. The pending request disables launch.
2. The server traces to a dry world surface, checks the vertical approach and takes 16 perimeter samples at a radius of 103 units. The highest and lowest samples may differ by at most 3.5 units.
3. If the point fails, the search expands in 36-unit rings out to 720 units. The first passing sample wins. A destination must be at least 160 horizontal units away.
4. The planner checks a vertical departure shaft and sweeps a hull along the predicted arc at intervals of at most 0.12 seconds. The local ceiling limits the apex, with 190 units of clearance. The planner tries the preferred height, up to 15 higher candidates and up to six lower candidates. Each must pass the same trajectory and collision checks.
5. The empty `VOne.Go` message requests a launch. The server checks the hardware and replans at launch request and at countdown expiry. A change of more than one unit in the accepted site requires confirmation.
6. **Cancel** sends the current flight number in `VOne.Cancel`. The server rejects stale numbers, other players and requests at or past the deadline. Exiting the seat before liftoff also cancels a player countdown.

![Three-second countdown with hatch, guidance and system status](images/countdown.jpg)

## Reference motion and feedback

The controller uses Source units and seconds. Instruments scale distance by 0.0254 for meters. The solver reads the current vertical gravity from `physenv` and accepts magnitudes from 300 to 900 units per second squared.

| Display event | Controller behavior |
| --- | --- |
| Liftoff | Two smooth velocity ramps raise the craft. Yaw follows the shortest signed turn. Retraction starts after nine units of clearance and lasts 0.75 seconds. The controller holds the body upright through retraction. |
| Ascent | Once the craft has cleared 112 units, stowed its feet and aligned, the controller starts the pitch program. A late handoff can trigger a new arc fit using measured height and vertical speed. |
| Coast | The nominal vertical acceleration equals gravity. Small corrections can still fire individual jets. |
| Flip | The attitude target rotates from forward pitch through vertical to a braking attitude near the apex. |
| Braking | The reference reduces horizontal speed to zero and reaches the terminal controller 76 units above the site at a nominal descent rate of 135 units per second. The struts extend during the burn. |
| Approach | The controller limits lateral speed by remaining distance and slows descent when the craft is off-center. Collision plates take on the velocity of their attachment points before contact. |
| Touchdown | The first qualifying contact starts a 0.26-second thrust taper. The server verifies stability after one second before reporting completion. A rebound, lateral impulse or excess tilt during this interval immediately reactivates the landing controller. The next contact supplies new touchdown measurements. |

The initial apex is the higher of the destination elevation and launch elevation plus 112, with a rise of `clamp(427 + 0.29 × horizontal distance, 522, 2940)`. The planner integrates smooth acceleration transitions analytically. Sampling one reference yields target position, velocity and acceleration at the same instant.

Each physics tick adds bounded position and velocity corrections to reference acceleration. The controller accounts for gravity and attached mass, transforms the requested force into body coordinates and mixes it with attitude and angular-rate corrections. Differential main thrust controls pitch and roll. Paired lateral jets combine translation with yaw. Wiremod applies the forces to the welded assembly. The reference never teleports the flight body.

![Four main engines firing with all four legs stowed during the ascent](images/ascent.jpg)

The cockpit plots a cached sample of the accepted reference. The server packs 33 pairs of normalized horizontal displacement and height into 165 digits, preserving the apex and brake events. A fresh trajectory fit replaces the sample. The moving symbol uses the actual position and inclination. After a disturbance the chart can show a correction while the timeline keeps advancing.

![Correcting course near the apex after a lateral impulse](images/correction.jpg)

## Recovery and limits

A delayed launch continues climbing while the controller tries to regain alignment. If the handoff exceeds its allowance by 1.65 seconds, the controller attempts a return to the departure site. After the apex, while more than 28 units above the target, the controller rechecks the approach approximately every 0.26 seconds. A blocked site expands the search radius to 900 units. A large diversion can trigger immediate terminal control.

The collision hull approximates the visible cabin. Moving objects can enter an already checked path. A nearby landing site or a clear route back is never guaranteed. Loss of a thruster in flight, excessive tilt, a 47-second timeout or leaving the vertical world bounds can cut power and enter **FAULT**. Remove the vehicle from outside with `vone_remove` or summon a replacement. Fuel consumption, atmospheric drag and structural damage simulation are outside this model.

![The lander approaching a rooftop with the four struts extended](images/landing.jpg)

## Display and effects

The left display rides on a wall-mounted arm. The moving frame, display plane and pointer projection share one transform. The display moves toward the pilot during planning, countdown and review, retracts over 0.64 seconds at liftoff and parks below the window when the seat is empty. The windscreen shows heading, height above ground, ground speed, vertical speed, pitch, roll and a destination marker. The marker and its range disappear when the line of sight leaves the glass or viewport, crosses the console or hits an obstruction. The client projects the curved rim from the pilot eye once, then tests the sight line against that outline before tracing the world.

**Launch** starts a three-second countdown with three centered indicators. The hatch, route and hardware checks appear in sequence at 0.55, 1.45 and 2.35 seconds. Each waits for the preceding check and its own readiness signal. These indicators follow the server clock. The server independently revalidates the launch.

In flight, a horizontal rail tracks seven events. During final approach a top-down view replaces the profile. The target stays at the center of this view, even when it disappears below the windscreen. The ship and its velocity vector move relative to it in cabin axes. The console reports horizontal offset, descent rate, drift and gear deployment.

![Top-down alignment, sink rate, drift and four deployed feet during final approach](images/alignment.jpg)

The server publishes telemetry every 0.08 seconds. A single `v1_timeline` snapshot carries the flight number, display mode, progress, clock and first skipped event. Only an accepted new countdown starts a new flight number. Rerouting and correcting an impact keep the existing number. The client rejects older flights, retains the greatest confirmed progress and advances a damped cursor even while the screen is out of view. Marker speed and frame time are bounded. The elapsed clock and the seven event markers use the same snapshot. The phase header follows the latest control state. Skipped events stay unlit and a fault freezes the marker.

The first qualifying contact lights **Touchdown**. **Landed** replaces the rail after stability is confirmed. An immutable report captures flight time to the last contact, horizontal ground track, peak rise from launch, peak three-dimensional speed, maximum tilt, maximum cross-track error during arc tracking, vertical speed magnitude at contact and horizontal error from the final accepted point. **Next Flight** dismisses the report locally. It cannot launch the vehicle.

![Landed report with the eight recorded values and Next Flight action](images/report.jpg)

The tapered shell, pointed crown, windscreen surround, interior trim and bell interiors use cached meshes. The boarding hatch lifts 4.1 units clear of the seal before sliding 54 degrees along two curved rails. Four telescoping links connect the rigid panel to the rails. Closing reverses the motion, including when the pilot changes direction halfway through the 0.74-second cycle. The underlying Nova seat has a 7.5-degree recline. The cushion, tread and camera are fitted to the standard seated animation. Custom player models can have different proportions.

![Open hatch with sliding guides, seat harness and footwell](images/hatch.jpg)

The struts pivot outward and telescope up beside the windscreen. Each foot follows its physical plate after deployment. The main exhaust reads positive thrust per nozzle. Signed side commands choose between two outlets on each lateral thruster. The server preserves short steering pulses between telemetry samples. All plume, glass and shadow effects are visual only.
