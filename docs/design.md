# System architecture

[Start here](../README.md) · [Flight guidance](guidance.md) · [Cockpit and rendering](cockpit.md) · [Validation](testing.md)

The pilot chooses a location. The server decides whether the vehicle can reach it and commands the thrusters. Source physics determines where the vehicle actually goes. The client presents both the plan and the measured motion. This separation lets the capsule respond to impacts while the pilot can still see the intended route.

## Execution model

[The entry point](../lua/autorun/vector_one.lua) runs only when `game.SinglePlayer()` is true and the active game mode is `sandbox`. It distributes the client modules and loads the controller or the cockpit for the appropriate Lua realm.

| Module | Responsibility |
| --- | --- |
| [flight.lua](../lua/vectorone/flight.lua) | Server. Owns the assembly, input validation, flight states, physics callback and telemetry. |
| [landinggear.lua](../lua/vectorone/landinggear.lua) | Server. Fits the ground plane, resolves four shoe positions and normals, limits descent and measures support. |
| [terrain.lua](../lua/vectorone/terrain.lua) | Shared. Defines world bounds, ceiling and column traces, chart framing and candidate peak heights. |
| [planner.lua](../lua/vectorone/planner.lua) | Server. Generates candidate routes, ranks them and asks the controller to test clearance. |
| [trajectory.lua](../lua/vectorone/trajectory.lua) | Server. Computes reference position, velocity, acceleration, body attitude and required thrust. |
| [ballistic.lua](../lua/vectorone/ballistic.lua) | Server. Defines air resistance and joins boost and braking to a passive, drag-limited arc. |
| [propulsion.lua](../lua/vectorone/propulsion.lua) | Server. Holds mass and force ratings and allocates collective, torque and translation to the eight jets. |
| [flightdata.lua](../lua/vectorone/flightdata.lua) | Shared. Encodes and decodes the plotted profile, signed thruster activity and landing statistics. |
| [timeline.lua](../lua/vectorone/timeline.lua) | Shared. Records event times, transmits one flight snapshot and interpolates the display. |
| [structure.lua](../lua/vectorone/structure.lua) | Client. Builds the cabin and exterior meshes, defines screen geometry and animates the hatch, legs and jets. |
| [cockpit.lua](../lua/vectorone/cockpit.lua) | Client. Handles the seat camera, chart input, console, landing view and windscreen projection. |
| [cameras.lua](../lua/vectorone/cameras.lua) | Client. Schedules external views and draws the camera column on the shared display. |

Garry's Mod supplies the world, Hunter collision models, constraints, Nova seat and rendering APIs. [Wiremod](https://github.com/wiremod/wire) supplies `gmod_wire_thruster`. Lua drives each thruster through input `A`. The flight computer runs in the addon itself. Vector One references game models and materials by path. The package includes no game or Wiremod assets. It requires no Expression 2 chip, Starfall processor, duplication file, prop pack, external service or map plugin.

## Coordinates and clocks

World X and Y span the ground plane. Positive Z points upward. The chart treats positive Y as north. Source yaw is converted to compass heading by `(90 − yaw) mod 360`. In the cabin, positive local X points forward, negative local Y points right and local Z follows the nose.

The controller uses Source units (SU), seconds and degrees. The instruments use 0.0254 m per SU. A position on the planned path represents a point 50 SU below the body origin in world Z. The tracker subtracts this offset from the measured body position. Collision sweeps add it back. The landing datum is the surveyed center height plus any extra belly clearance needed on a slope. A nominal end-of-path height of 76 SU puts the body center 126 SU above that datum.

Three time bases serve different purposes.

| Clock | Origin | Use |
| --- | --- | --- |
| Countdown | Launch accepted | Three-second confirmation window and sequential indicators. |
| Airborne time | Liftoff | Flight limit, timeline and report. The report stops at the contact that leads to stable support. |
| Reference time | Release from the upright climb | Sampling the selected trajectory. A late release shifts this origin. |

## Physical vehicle

`VectorOne.ship` holds one assembly. Its parts list includes spawned entities and welds. Assembly begins with motion disabled. The controller registers parts before completing their setup so a failed assertion can remove the partial vehicle. It wakes the body once the seat, canopy, engines and feet are ready.

| Part | Quantity | Mass per part | Function |
| --- | ---: | ---: | --- |
| Root body | 1 | 128 | Reference pose, velocity, collision and replicated state. |
| Upper shell | 1 | 6 | Welded collision volume centered 70 SU above the root. |
| Main thrusters | 4 | 9 | Axial force and pitch and roll moments. |
| Lateral thrusters | 4 | 9 | Signed horizontal force and yaw moment. |
| Contact plates | 4 when fitted | 9 | Load-bearing foot contacts at a radius of 98 SU. |

The mixer uses a base mass of 206, rising to 242 with all four plates. The parented prisoner pod uses the Nova jeep seat, is non-solid and contributes no separate welded mass. The rendered shell and leg mechanisms follow the physical assembly. The collision geometry approximates their shape.

Each plate is a separate rubber contact welded at the calculated height and angle for that landing. The welds carry the parked weight. The controller damps vertical motion with the main thrusters during load transfer. Retraction removes the plates. During deployment the visible legs can be moving while the physical plates are still absent. Near the ground each plate inherits the velocity at its attachment point and the body's angular velocity. This limits the impulse that a stationary plate would introduce when welded to a moving craft.

## Ownership and requests

The spawn commands require the player to be outside a vehicle. The server searches for a site before replacing a parked or faulted capsule. Boarding uses the owner's **Use** input, an empty seat, a ready vehicle, a distance check and an aim check. A delayed entry verifies that the same vehicle still exists. Exiting during countdown cancels a player launch before the deadline. On the ground the exit search tests eight directions for clear standing room.

The server accepts the following messages only from the seated owner, in the indicated state, on a vehicle outside test mode.

| Message | Payload | State | Effect |
| --- | --- | --- | --- |
| `VOne.Pick` | Two signed 16-bit integers | `READY` | Request world X and Y. The server derives elevation, the accepted site and a route. |
| `VOne.Go` | Empty | `READY` | Revalidate an approved plan and begin countdown if the vehicle passes inspection. |
| `VOne.Cancel` | Unsigned 32-bit flight number | `COUNT` | Cancel the matching countdown before its deadline. |

Selection uses a 150 ms minimum planning interval. A burst of clicks updates one pending point and clears launch authorization. When the timer fires, it checks the queue entry, player, vehicle and state again. An expired timer cannot consume a different request. An out-of-bounds click invalidates the plan.

Three positions can coexist. `request` holds the pilot's selection, `goal` is the active landing site and `arc.finish` is the endpoint used to fit the reference. A diversion can move the goal while the computer is still following that reference.

## State transitions

| State | Entry and exit |
| --- | --- |
| `READY` | Parked, selecting a route or reviewing a landing. A valid plan enables launch. The report is a client view of this state. |
| `COUNT` | A new flight number identifies the countdown. Cancellation retains the route. Expiry triggers another inspection and plan. |
| `LIFT` | The capsule rises upright, stows the legs and turns toward the route. Failure to release can lead directly to a return attempt. |
| `BOOST`, `PITCH` | The reference clock starts. Both phases appear as **Ascent**. |
| `COAST`, `FLIP`, `BRAKE` | The reference determines the crossing, turn and braking times. A low approach or diversion can shorten this sequence. |
| `CAPTURE`, `LAND` | Terminal feedback closes the remaining position and velocity errors. These states can alternate as alignment changes. |
| `SETTLE` | Contact triggers a thrust taper. A disturbance restores terminal control. Stable support generates the report and returns to `READY`. |
| `FAULT` | The controller stops commanding thrust. An external removal or replacement ends the faulted assembly. |

The server checks body physics, seat, upper collision shell, all eight thrusters and four plates before launch. The body must be free to move. At countdown expiry, tilt must be at most 7° and speed at most 20 SU/s. Both launch checks rerun planning. A site change greater than 1 SU in three dimensions requires confirmation.

## Updates and cleanup

`VOne.Physics` runs on the server tick. The controller reads the current state, generates an acceleration and attitude demand and sends bounded commands to the jets. `VOne.Telemetry` publishes display data every 0.08 seconds. The client renders between samples using the replicated entity pose and cached data. A display refresh cannot start a flight.

The root, seat and physics object must remain valid. Losing one removes the assembly. A controller exception stops the jets and enters `FAULT` if the body survives. `vone_remove` accepts an outside owner with a parked or faulted vehicle. Map cleanup removes the active craft. Teardown clears the shared reference, ejects a seated pilot when necessary and removes tracked entities and constraints in reverse order.

[Follow a destination through the flight controller](guidance.md) · [Trace telemetry to the displays](cockpit.md)
