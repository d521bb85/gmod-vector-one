# How Vector One flies

Vector One runs in single-player Sandbox on `gm_construct`. The map bounds, survey heights and clearances are specific to that map. The server simulates one craft. The client draws its cabin, instruments and exhaust.

## Runtime dependencies

| Component | Role |
| --- | --- |
| Garry's Mod | Source physics, Hunter collision models, the Nova seat, constraints, brush traces, materials and rendering. |
| [Wiremod](https://github.com/wiremod/wire) | Eight `gmod_wire_thruster` entities. The controller drives input `A` directly from server Lua. |

No Expression 2 chip, Starfall processor, duplication tool, prop pack, external service or separate map download is required. Models and materials are referenced by their in-game paths. The repository contains the addon code and screenshots, with no bundled game or Wiremod assets.

## Code map

| File | Realm | Responsibility |
| --- | --- | --- |
| [vector_one.lua](../lua/autorun/vector_one.lua) | Both | Map and game mode checks, client distribution and startup order. |
| [flight.lua](../lua/vectorone/flight.lua) | Server | Part ownership, seat, collision tests, state transitions, feedback control and telemetry. |
| [trajectory.lua](../lua/vectorone/trajectory.lua) | Server | Climb, yaw schedule, reference trajectory and attitude. |
| [timeline.lua](../lua/vectorone/timeline.lua) | Both | Flight snapshots, monotonic display state and marker interpolation. |
| [structure.lua](../lua/vectorone/structure.lua) | Client | Procedural hull, glazing, landing struts, shadows and exhaust. |
| [cockpit.lua](../lua/vectorone/cockpit.lua) | Client | Seat camera, pointer projection, map layers, instruments and flight events. |

## From a click to a route

The 1440 × 626 panel sits in cabin coordinates. Its screen projection maps pointer positions to panel pixels. The chart converts those pixels to world X and Y. North is positive Y. The compass converts Source yaw to a clockwise heading with `(90 - yaw) % 360`.

The satellite layer uses an orthographic render to a 1024 × 1024 texture. The terrain layer samples a 106 × 90 grid in batches of three rows per frame. Height, surface normal, material and water contents determine the colors. Both views use the same coordinate transform. The server checks clearance independently.

1. The client sends two signed 16-bit integers in `VOne.Pick`. Only the seated owner of a ready craft can submit a request. Each coordinate must be within ±13,000 Source units.
2. The server traces to a dry world surface, checks the vertical approach and takes 16 perimeter samples at a radius of 103 units. The highest and lowest samples may differ by at most 3.5 units.
3. If the point fails, the search expands in 36-unit rings out to 720 units. The first passing sample wins. A destination must be at least 160 horizontal units away.
4. The planner checks a vertical departure shaft and sweeps a hull along the predicted arc at intervals of at most 0.12 seconds. It can try 16 apex heights in 195-unit increments up to world Z 4320.
5. The empty `VOne.Go` message requests a launch. The server checks the hardware and replans at launch request and at countdown expiry. A change of more than one unit in the accepted site requires confirmation.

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
| Touchdown | The first qualifying contact starts a 0.26-second thrust taper. The server verifies stability after one second before reporting completion. A bounce can return control to the landing controller. |

The initial apex is the higher of the destination elevation and launch elevation plus 112, with a rise of `clamp(427 + 0.29 × horizontal distance, 522, 2940)`. The planner integrates smooth acceleration transitions analytically. Sampling one reference yields target position, velocity and acceleration at the same instant.

Each physics tick adds bounded position and velocity corrections to reference acceleration. The controller accounts for gravity and attached mass, transforms the requested force into body coordinates and mixes it with attitude and angular-rate corrections. Differential main thrust controls pitch and roll. Paired lateral jets combine translation with yaw. Wiremod applies the forces to the welded assembly. The reference never teleports the flight body.

![A pair of lateral jets correcting a simulated disturbance above gm_construct](images/correction.jpg)

## Recovery and limits

A delayed launch continues climbing while the controller tries to regain alignment. If the handoff exceeds its allowance by 1.65 seconds, the controller attempts a return to the departure site. After the apex, while more than 28 units above the target, the controller rechecks the approach approximately every 0.26 seconds. A blocked site expands the search radius to 900 units. A large diversion can trigger immediate terminal control.

The collision hull approximates the visible cabin. Moving objects can enter an already checked path. A nearby landing site or a clear route back is never guaranteed. Loss of a thruster in flight, excessive tilt, a 47-second timeout or a high-altitude limit can cut power and enter **FAULT**. Remove the vehicle from outside with `vone_remove` or summon a replacement. Fuel consumption, atmospheric drag and structural damage simulation are outside this model.

![The lander approaching a rooftop with the four struts extended](images/landing.jpg)

## Display and effects

The server publishes telemetry every 0.08 seconds. A single `v1_timeline` snapshot carries the flight number, display mode, progress, clock and first skipped event. Only an accepted new countdown starts a new flight number. Rerouting and correcting an impact keep the existing number. The client rejects older flights, retains the greatest confirmed progress and advances a damped cursor even while the screen is out of view. Marker speed and frame time are bounded. The clock and labels use the same snapshot. Skipped events stay unlit and a fault freezes the marker.

The visible body uses cached triangle meshes. Each foot follows its physical plate after deployment. The main exhaust reads positive thrust per nozzle. Signed side commands choose between two outlets on each lateral thruster. The server preserves short steering pulses between telemetry samples. All plume, glass and shadow effects are visual only.
