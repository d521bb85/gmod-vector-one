# Flight validation

## v0.8.1 cockpit and recovery checks

Four additional uncrewed flights in single-player Sandbox reached **READY**. Offsets refer to the site accepted by the controller, including any diversion. These flights are separate from the v0.8.0 CSV.

| Map | Test | Airborne time | Touchdown speed | Final offset |
| --- | --- | ---: | ---: | ---: |
| `gm_bigcity` | Street to rooftop, 75.5 m rise to apex | 9.67 s | 0.17 m/s | 0.4 cm |
| `gm_construct` | Cancel, restart and inject a sideways impulse near the apex | 10.42 s | 0.17 m/s | 0.5 cm |
| `gm_construct` | Block the roof in coast, divert by 3.66 m | 10.42 s | 0.17 m/s | 1.0 cm |
| `gm_construct` | Add downward, lateral and angular velocity while braking | 10.35 s | 0.17 m/s | 1.4 cm |

Two separate failure checks covered a blocked destination during countdown and the loss of a main thruster after liftoff. The former stopped the launch and requested confirmation. The latter triggered **THRUSTER LOST** and zeroed the surviving jets. Wiremod logged an invalid physics object warning during deliberate thruster removal. This test verifies cutoff only.

In-game captures covered the hatch travel, canceled and restarted countdowns, the profile and final alignment. Sight-line probes checked a visible point, a point behind the pilot, a point above the rim, terrain occlusion, the sill, the area below the craft and a return to visibility. The tests used the pilot camera without a seated player.

## v0.8.0 validation

[Recorded flights (CSV)](flights.csv) includes start and target coordinates in Source units, flight statistics in SI units and the final controller state.

### Route tests

Two uncrewed runs in single-player Sandbox used the in-game controller, Wiremod thrusters, physical landing feet and normal gravity. The first run flew 24 legs. The second flew 19. Each accepted leg went from countdown through liftoff, boost, pitch, coast, flip, braking, capture, landing and settling to **READY**. No sampled server progress value regressed by more than 0.001.

| Map | Landings | With impulse | Surfaces and route | Largest final offset |
| --- | ---: | ---: | --- | ---: |
| `gm_construct` | 10 | 6 | Concrete, roof and grass at three elevations | 1.1 cm |
| `gm_flatgrass` | 5 | 3 | Raised concrete platform and grass below world zero | 1.1 cm |
| `gm_bigcity` | 5 | 3 | Street and tar paper roof among tall buildings | 1.1 cm |
| `gm_valley` | 5 | 3 | Concrete to raised terrain | 1.1 cm |
| `gm_isles` | 3 | 2 | Short hop on the island | 1.1 cm |
| `gm_genesis` | 5 | 3 | Outdoor grass | 1.1 cm |
| `gm_fork` | 5 | 3 | Concrete near the eastern map boundary | 1.1 cm |
| `gm_boreas` | 5 | 3 | Uneven snowy ground | 1.6 cm |

The first proposed crossing on `gm_isles` returned **NO CLEAR ARC**. The second run tried alternate points and flew an 8.7 m route. Rejected requests do not count as flights.

The 43 flights covered 8.7–145.2 m of horizontal travel. Peak rise above the departure surface reached 75.8 m. The runs included 26 impulses across or against the flight path, some with added angular velocity. Reported downward speeds at contact were 0.15–0.17 m/s. Median final horizontal error was 0.6 cm relative to the accepted site. These are game measurements on selected routes.

## Rebound tests

A third run repeated one flight per route on the final controller, including two on `gm_construct`. The harness applied 140 units/s upward and 47 units/s sideways to the main body 0.33 seconds after initial contact. All nine flights left the settling state, made fresh contact and returned to **READY**. The report used the second touchdown time. Final offsets were 7.8–8.3 cm. No sampled progress value regressed.

Together the three runs recorded **52 landings on eight maps**. The first two runs preceded the final rebound handling and chart rendering changes.

### Recovery checks on gm_construct

| Injected condition | Observed behavior |
| --- | --- |
| Cancel a countdown, then restart | The route remained selected and the next countdown used a new flight number. |
| Place a frozen block on the chosen roof during countdown | The vehicle stayed grounded and asked for confirmation of a new point. |
| Add the same obstacle during coast | The controller moved the target 144 units (3.66 m), landed 1.0 cm from it and reported **Adjusted landing site**. |
| Hold the gear stow timer past the departure deadline | The vehicle returned to launch, settled and reported **Returned to launch**. |
| Add downward, sideways and rotational velocity during braking | The vehicle settled 1.4 cm from the target with 0.17 m/s vertical speed at contact. |
| Remove a main thruster during liftoff | The controller entered **FAULT**, reported **THRUSTER LOST** and zeroed all remaining commands. This test ends at power cutoff. |

These fault injections are separate from the three runs. A test harness ran the flights and captured the game camera at the pilot eye point without boarding. The captures use live game geometry and telemetry. They do not measure comfort, player model fit or mouse accuracy for every aspect ratio.

## Cost and repeatable tests

The second run timed the server physics callback with `SysTime()`. Across nine map visits, the median per visit ranged from 0.052 to 0.114 ms and the 95th percentile from 0.105 to 0.221 ms. The longest single callback took 8.51 ms. These figures include countdown revalidation and exclude rendering, initial point selection and the time spent by the harness looking for another route.

On `gm_construct`, a separate cockpit check timed the chart callback during initial rendering. A six-row batch peaked at 27.1 ms. With a coarse preview and a time check after each row, the observed peak was 10.9 ms. Full refinement took more frames. This single comparison is hardware-dependent.

Run `python tools/dev.py check` after [setup](../CONTRIBUTING.md). The offline tests compile production Lua, replay the controller with engine stubs and check the following cases.

- Twelve reference arcs, seven vertical climbs and a sweep over five gravities, twelve distances, six elevation changes and eight headings. Of 2,880 inputs, 2,118 produced sampled trajectories and 762 were outside the solver envelope.
- World limits, stepped sky, low ceilings, water, gear loss, failed assembly, rapid destination changes, stale timers and cancellation ownership.
- Timeline updates at 20, 30, 60, 144 and 240 FPS, with stale and missing samples, diversions, faults and a second flight.
- Pointer projection, map controls, button availability, registered font sizes, sequential preflight indicators, ten flight states and dismissal of the landing report.
- Windscreen visibility, obstruction by the console or terrain, reacquisition and independent landing alignment through touchdown.

The game checks cover selected surfaces and disturbances. Newly moving obstacles, custom maps, player models and changed physics settings can produce other outcomes.
