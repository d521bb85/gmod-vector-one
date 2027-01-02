# Validation

[Development setup](../CONTRIBUTING.md) · [Flight guidance](guidance.md) · [Cockpit](cockpit.md) · [Recorded flights](flights.csv)

## What each test measures

| Method | Question | Scope |
| --- | --- | --- |
| Lua 5.1 tests with engine stubs | Do the algorithms, input handlers and state transitions meet their contracts? | Repeatable without the game. The stubs approximate terrain, clocks, rendering and entities. |
| Planner replay in a loaded map | Can a reference path clear the map's collision geometry? | Exercises site selection and hull sweeps. The vehicle stays on the ground. |
| Physical flights in single-player Sandbox | Can the controller fly and settle with Wiremod thrust, constraints and contact forces? | Measured on selected maps, routes and disturbances. |
| Cockpit captures and geometry probes | Do the console, markers and camera views agree with the simulated world? | Checks framing and visibility in sampled poses. Pilot comfort and model fit also need a seated player. |

Game measurements below describe the stated test conditions. The CSV and the individual experiments are separate datasets. A route rejection, an interrupted test and a completed landing have different meanings. Only completed flights enter the landing counts.

## Repeatable checks

Run `python tools/dev.py check` after [setup](../CONTRIBUTING.md). The [test driver](../tools/test.py) compiles each production Lua file, checks module paths, runs the Lua suite and verifies local documentation links.

| Suite | Coverage |
| --- | --- |
| [Controller and trajectory](../tests/run.lua) | Startup, assembly rollback, component loss, world limits, sky and ceiling changes, water, site validation, queued clicks, stale timers and countdown ownership. Twelve reference arcs, seven vertical climbs and a 2,880-case parameter sweep. |
| [Engine activity](../tests/engines.lua) | All 6,561 combinations of positive, negative and idle commands across eight jets. Checks missed pulses, cutoff, missing entities and consistency with exhaust signals. The cockpit tests verify all four bell positions and eight exhaust directions. |
| [Landing gear](../tests/landinggear.lua) | 1,296 combinations of terrain angle, grade direction and heading. Gaps, steps, sole corners, leg travel, all 16 support patterns, engine cutoff and stability under full load. |
| [Planner](../tests/planner.lua) | Reference position, velocity, acceleration and attitude. Delayed departure, ranking, powered cruise, speed limits, drag, braking and detours. Basin, ridge, left and right bypass, obstructed approach and closed corridor. |
| [Timeline](../tests/timeline.lua) | Event times, cursor and gate order at 20, 30, 60, 144 and 240 FPS. Late release, new fit, skipped stages, extended approach, bounce, delayed or missing telemetry, fault and repeat launch. |
| [Cockpit](../tests/cockpit.lua) | Angled projection, button hit areas, input interruption, drag thresholds, anchored zoom, cache reuse, clipped paths, display modes, font sizes, preflight order, captions, sight lines and report dismissal. |
| [Console](../tests/console.lua) | Physical arm lengths, elbow clearance, centering, travel and window coverage in planning, countdown, flight, landing and parking. Checks 101 offsets per opening for inverted or crossing edges and compares the glass perimeter with the inner seal. |
| [Cameras](../tests/cameras.lua) | Body-relative camera poses, view order, capture budget at 20, 60, 144 and 240 FPS, nested renders, an empty seat, reboarding and capture failure. |

The trajectory sweep spans five gravities, twelve distances, six changes in elevation and eight headings. Of 2,880 inputs, 2,112 yield sampled ballistic trajectories and 768 fall outside that single-arc envelope. The planner suite also checks 61 reference cases. A rejected direct arc can still have a valid route at another altitude or with a powered segment.

[Guidance tests](../tests/guidance.lua) reconstruct the force and torque of 4,859 nozzle mixes. The yaw allocator uses less absolute command than an equal split in 296 cases and never more in this grid. On 165 open routes the impulse estimates agree within 2% with 240 samples in world coordinates. Tests check the endpoint state, the continuity of the 97 passive arcs and the loss of mechanical energy throughout free flight. The set includes 56 stretched crossings.

## Rooftop departures on gm_bigcity

A replay from (1649.26, −9440.54, 446.55) to (2611, −10809, −11143.97) tested the planner against the loaded map. The original flight took 27.66 s and climbed 60.7 m above launch. The selected alternative cleared the roof with a 120 SU lateral bow and 17.3 m of rise. Its estimated time to contact was 16.72 s, including lift and a nominal 1.72 s approach. The destination was occupied during replay, so this estimate covers a hull sweep with the original capsule excluded.

Three physical flights from the same roof used nearby clear sites. Each destination is in Source units. The second flight received an extra (120, 12, 24) SU/s during cruise.

| Destination | Time to contact | Apex rise | Final offset |
| --- | ---: | ---: | ---: |
| (3411, −10809, −11144) | 17.94 s | 30.1 m | 0.5 cm |
| (3011, −9809, −11136) | 20.40 s | 61.9 m | 0.4 cm |
| (1611, −10809, −11144) | 15.40 s | 8.4 m | 0.5 cm |

All three flights reached `READY`. The profile cursor never moved backwards in 540 samples from lift through braking. A separate rendering test moves the measured position across the landing axis at a fixed cursor and compares the drawn vertices. The [descent capture](images/roof-descent.png) uses recorded telemetry from the first flight and the in-game display renderer.

## Flight guidance on gm_boreas

The [flight comparison](boreas-guidance.csv) records six paired cases and four additional disturbance flights in single-player Sandbox with Wiremod at 15 ms per tick. The baseline uses commit `7f5365c`. Both runs use the same requested sites and starting headings. Initial settling can shift an origin by a fraction of a Source unit. Case 2 includes a world velocity change of (120, 12, 24) SU/s during coast in both runs.

**Command impulse** sums each channel's absolute Wire command multiplied by its force rating and the physics tick interval from lift through load transfer. This includes reverse commands and attitude corrections. It is a proxy for actuator use. The baseline models air resistance only in horizontal powered motion, so these comparisons include changes in simulated physics as well as control and route choice.

| Range | Guidance | Time in seconds, baseline → guidance | Change in summed command impulse |
| ---: | --- | ---: | ---: |
| 27.59 m | Ballistic | 8.35 → 8.28 | −0.9% |
| 99.47 m | Powered | 11.55 → 11.55 | −0.7% |
| 218.22 m | Ballistic | 12.40 → 12.33 | +5.1% |
| 416.36 m | Powered | 15.55 → 17.70 | +24.2% |
| 627.61 m | Powered | 23.08 → 22.45 | −9.0% |
| 910.43 m | Powered | 28.56 → 27.88 | −12.5% |

Across the six pairs, total RCS command impulse fell 48.7%, main impulse fell 1.1%, combined impulse fell 2.5% and total flight time rose 0.7%. The 416 m descent switched from a vacuum arc peaking at 72.0 m/s to a powered crossing peaking at 42.5 m/s. The two longest crossings used 11.0% less combined impulse and took 2.5% less time in aggregate. Individual routes can take longer or require more thrust.

The four disturbance cases add velocity to the central body during coast (160, −45, −70), braking (24, 128, −160), settling (47, 0, 140) and reversal (110, 45, 65) in world SU/s. The first two share one assembly. The settling case lifted the craft off its feet and produced two contact events. All ten guidance flights ended in `READY` with four supported feet. The largest measured horizontal offset was 1.36 cm. The harness also checked all eight signed indicators against Wire commands at 2,145 sampling instants.

A separate planner replay on 12 sites checked the swept paths between release and terminal approach for all 132 directed pairs. It found 53 ballistic and 79 powered solutions, including nine lateral detours. The mean planning time was 8.08 ms and the slowest case took 43.45 ms. These timings exclude the initial ground survey, the liftoff shaft and rendering. The replay measures clearance only.

## Adaptive gear on gm_boreas

The [slope trials](boreas-slopes.csv) cover 11 uncrewed flights in single-player Sandbox with Wiremod at a 15 ms physics tick. Two sequences of five and three flights used the same assembly within each sequence. This exercised retraction and repeat launch from sloping terrain. Three separate tests applied a velocity change of 47 SU/s along world X and 140 SU/s upward to the body 0.33 s after first contact. Each of those three trials recorded two touchdown events.

| Case | Flights | Accepted grades | Final horizontal error |
| --- | ---: | --- | --- |
| Standard approaches and repeat launches | 8 | 0.13°–11.93° | 0.3–1.5 cm |
| Rebound on sloping terrain | 2 | 8.11° and 11.93° | 0.4 and 0.5 cm |
| Rebound on nearly level terrain | 1 | 0.13° | 8.5 cm |

All 11 reached `READY`. Two requests moved by 36 and 72 SU during site selection. The error column measures distance to the accepted site. The harness measured tilt, support and drift again 1.3 seconds after the report. All four shoes remained supported in every case. The largest measured final tilt was 0.138°. These trials sample specific sites on the map.

![In-game replay of the fourth landing in the first sequence on a 7.6 degree slope](images/boreas-landing.png)

## Engine activity on gm_boreas

A separate three-flight sequence replayed the first three routes from the slope trials. A test harness sampled the same telemetry writer as the flight controller, comparing the signed states of all eight channels with their Wire commands at 463 sampling instants. All samples matched. The second flight received an additional velocity of (120, 12, 24) SU/s in world coordinates during coast. All three flights settled and reached `READY`. The console captures in the [pilot guide](pilot.md) and [cockpit guide](cockpit.md) use the in-game display renderer with recorded telemetry from the first flight.

## In-game test procedure

Use single-player Sandbox with Wiremod enabled. Record the map, gravity, starting pose, requested and accepted points, route type and any intervention. Turn on `vone_log 1` to record events in `garrysmod/data/vectorone/flight.txt`. Turn it off with `vone_log 0`. The event log and the measurement CSV have different formats.

1. **Spawn and board.** Use `!v1` on open ground. Approach and retreat while the hatch moves. Check the seal, rails, handle and rear jet fairing throughout travel. Board with **E** and inspect the seat, footwell and floor-mounted support using **Left Alt**.
2. **Plan.** Select points near each chart edge. Drag across the toolbar and release over **Launch**. Verify that neither the selection nor the flight state changes. Wheel over a landmark, test both zoom buttons and both centering methods. Pan until one endpoint and then both leave the chart. Only the intersecting part of the track should remain. Click each camera and the divider. No navigation action should be sent.
3. **Arm and cancel.** Try a burst of clicks, start a countdown, cancel it and restart. Confirm the last request wins, the route survives cancellation and all three indicators clear and then complete in order. Block the site during countdown and check that liftoff is withheld.
4. **Fly.** Try a short hop, a turn close to 180°, uphill and downhill routes and a long crossing. Check simultaneous climb, stow and yaw, followed by pitch-over with the legs clear. Watch the arm retract. Check event spacing and the three camera views during acceleration and braking.
5. **Recover.** In an isolated test session, obstruct a destination in coast or apply a controlled impulse. Check the correction or diversion message, the accepted site and continuous timeline. The windscreen should lose an occluded target and reacquire it when visible. Alignment should remain readable throughout landing.
6. **Land and repeat.** Check all four plates, stable support, the report and the returning navigation panel. Use **Next Flight** and verify that the chart opens at the landing site. Fly again and check the new trip clock.
7. **Clean up.** Exit and run `vone_remove`. Check the seat, jets, hidden physics parts, plates and constraints. Test map cleanup with a separate craft.

A useful set of environments includes `gm_construct` for roofs and props, the low ground on `gm_flatgrass` for negative world elevations, `gm_bigcity` for buildings and a terrain map with steep changes in height. Add an open map for long traverses. Save unrelated builds before changing maps or injecting faults.

## Flight records on eight maps

The datasets below cover separate controller configurations. Their speeds, attitude, performance and landing statistics describe those recorded trials. The paired guidance results above use the current drag and thrust model.

[flights.csv](flights.csv) contains **52 landings**. Each row identifies the series, map and scenario. Start and target XY coordinates use Source units. The column suffixes give the units for time, distances, speed and tilt. Final offset is horizontal distance to the **accepted site**, including a diversion. A small offset can coexist with a large change from the requested point.

### Route tracking and disturbance rejection

Series 1 and 2 contain 24 and 19 flights at normal gravity. The 43 flights include 17 undisturbed references, 17 coast impulses and nine flip impulses. The impulses act across or against the route and can include angular velocity.

| Map | Landings | With impulse | Surface or route | Largest final offset |
| --- | ---: | ---: | --- | ---: |
| `gm_construct` | 10 | 6 | Concrete, roof and grass at three elevations | 1.1 cm |
| `gm_flatgrass` | 5 | 3 | Raised concrete and grass below world zero | 1.1 cm |
| `gm_bigcity` | 5 | 3 | Street and tar paper roof among tall buildings | 1.1 cm |
| `gm_valley` | 5 | 3 | Concrete to raised terrain | 1.1 cm |
| `gm_isles` | 3 | 2 | Short island hop | 1.1 cm |
| `gm_genesis` | 5 | 3 | Open grass | 1.1 cm |
| `gm_fork` | 5 | 3 | Concrete near the eastern boundary | 1.1 cm |
| `gm_boreas` | 5 | 3 | Uneven snow | 1.6 cm |

Ground track ranged from 8.7 to 145.2 m. Maximum rise above departure was 75.8 m. Vertical speed at contact was 0.15–0.17 m/s and median final offset was 0.6 cm. All 43 flights reached `READY`. No sampled server progress value regressed by more than 0.001. One proposed island crossing returned **No clear arc** during site selection. The accepted island route measured 8.7 m.

### Rebound

Series 3 covers nine routes, including two on `gm_construct`. At 0.33 s after first contact the harness added 140 SU/s upward and 47 SU/s sideways to the root. All nine vehicles left `SETTLE`, regained contact and reached `READY`. The reported flight time used the second contact. Final offsets were 7.8–8.3 cm. No progress regression was recorded.

## Route selection and long flights

### Terrain clearance on `gm_isles`

A map replay used 13 sites, a fixed starting heading and 154 directed pairs at least 160 SU apart. The planner found 138 ballistic and 16 powered references. A restricted search on the same geometry found 131 of those routes. The difference of 23 measures the reach of the candidate search. The following four physical flights tested specific paths through that terrain.

| Scenario | Airborne time | Touchdown speed | Final offset |
| --- | ---: | ---: | ---: |
| Powered uphill crossing | 16.50 s | 0.17 m/s | 0.9 cm |
| Delayed pitch over a ridge | 11.71 s | 0.17 m/s | 1.1 cm |
| Powered downhill crossing | 13.63 s | 0.17 m/s | 1.7 cm |
| Powered lateral detour | 18.54 s | 0.17 m/s | 1.1 cm |

All four reached `READY`. The ridge route used a site 36 SU from the request. The detour used an 860 SU lateral displacement around a virtual obstruction in the sweep test. The vehicle itself flew under physics control. A separate detour trial stopped when another vehicle approached the test area.

### Speed and braking on `gm_genesis`

Six uncrewed flights reached `READY`. Speed here is the planned horizontal component along the direct track. Brake range is the measured horizontal distance to the site on the first braking tick. Time runs from liftoff to contact.

| Ground track | Profile | Speed | Brake range | Time | Touchdown speed | Final offset |
| ---: | --- | ---: | ---: | ---: | ---: | ---: |
| 71.9 m | Ballistic | 21.4 m/s | 7.8 m | 7.65 s | 0.17 m/s | 0.8 cm |
| 457.2 m | Ballistic | 44.4 m/s | 57.2 m | 16.65 s | 0.17 m/s | 0.6 cm |
| 711.2 m | Powered | 46.2 m/s | 122.9 m | 24.33 s | 0.17 m/s | 1.0 cm |
| 862.1 m | Powered | 48.1 m/s | 133.9 m | 26.97 s | 0.17 m/s | 1.0 cm |
| 1,050.9 m | Powered | 49.3 m/s | 137.3 m | 30.51 s | 0.17 m/s | 0.9 cm |
| 1,052.1 m | Detour with impulse | 49.1 m/s | 141.3 m | 30.60 s | 0.17 m/s | 0.8 cm |

On the 1,050.9 m crossing, 118 steady cruise samples averaged 51.4° of forward pitch and 34.2% command per main engine. All four side commands were zero throughout those samples. The detour combined a virtual obstruction and an impulse about nine seconds after release. The controller recovered from a 0.48 m cross-track error.

A controlled experiment capped cruise at 1,640 SU/s for three crossings of about 1.05 km. The direct crossing, a lateral bypass and a crossing with a lateral, aft and upward impulse at nine seconds after release each lasted 33.51 s. All three reached `READY` with 0.17 m/s vertical speed at contact and a 1.0 cm offset. The direct flight averaged 41.9° of pitch and 28.6% command per main across 164 steady cruise samples, with zero side commands. After the impulse the lateral engines corrected the displacement and returned to idle.

For 155 site pairs, both the fixed cap and the range-dependent schedule produced clear paths. From release to terminal approach, the range-dependent plan saved over 0.01 s for 93 pairs. The other 62 differed by at most 0.01 s. Separate offline comparisons covered 1,680 combinations of distance, gravity, elevation change, headroom and starting heading. These comparisons measure reference duration only.

## Recovery and fault handling

Four uncrewed trials reached `READY` with 0.17 m/s vertical speed at contact.

| Map | Intervention or route | Airborne time | Final offset |
| --- | --- | ---: | ---: |
| `gm_bigcity` | Street to roof with 75.5 m rise to apex | 9.67 s | 0.4 cm |
| `gm_construct` | Cancel, restart and add a sideways impulse near the apex | 10.42 s | 0.5 cm |
| `gm_construct` | Freeze a block on the roof in coast | 10.42 s | 1.0 cm |
| `gm_construct` | Add downward, lateral and angular velocity while braking | 10.35 s | 1.4 cm |

Cancellation preserved the route and the restart used a fresh trip number. Blocking the roof in coast moved the target by 144 SU (3.66 m) and produced **Adjusted landing site**. Blocking it during countdown held the craft on the ground for confirmation. Holding the stow timer past the departure deadline produced **Returned to launch** after settling.

Removing a main thruster during liftoff triggered `FAULT`, displayed **THRUSTER LOST** and zeroed the surviving jets. Wiremod logged an invalid physics object warning during deliberate removal. This test ends at power cutoff and provides no evidence of a safe landing after engine loss.

## Display and performance measurements

- **Timing.** A 708.9 m flight on `gm_genesis` recorded its seven events at 0, 1.185, 6.795, 16.110, 16.755, 22.455 and 24.180 s. Cruise occupied about 336 pixels on the 872-pixel rail. The turn occupied about 23 pixels.
- **Visibility.** Pilot-eye probes covered an unobstructed site, terrain occlusion, the sill, points behind, above and below the cabin, and return to visibility. Unoccupied camera captures also covered hatch travel, restart, the profile and final alignment.
- **Cameras.** Seated checks on `gm_genesis` covered rest and powered cruise at 49.3° pitch. The nose image included the horizon, the engine image showed two lit bells and the side image showed the stowed leg. Client render probes varied pose, gear and thrust independently.
- **Framing.** At the centerline the console covers 33.7% of the projected glass height for planning and 22.0% in flight. Pilot-eye captures on `gm_bigcity` at 1536 × 864 show the raised chart and the lowered flight profile with all three cameras. A side view checks the clearance between the arm and boots. Automated framing checks cover 4:3, 16:10, 16:9, 21:9 and 32:9.
- **Assembly fit.** A client probe sampled 101 deployment fractions for each leg at −31, 0 and +16 SU of trim. All 1,212 brace roots stayed seated in the belly profile. Across 202 console poses the moving wrist bearings cleared the rear cover by at least 0.12 SU. These checks cover rendered parts in body coordinates. The physical contact plates follow the terrain separately.
- **Physics.** Series 2 measured the server callback with `SysTime()`. Across nine map visits the median per visit ranged from 0.052 to 0.114 ms and the 95th percentile from 0.105 to 0.221 ms. The longest callback took 8.51 ms. This includes countdown revalidation and excludes rendering, initial point selection and harness searches.
- **Chart.** On `gm_construct` a fixed six-row batch peaked at 27.1 ms. A coarse preview with a time check between rows peaked at 10.9 ms and spread full refinement over more frames. Actual frame times depend on the hardware and map geometry.

Custom physics settings, terrain, player models, moving obstacles and rendering workload can change these results. For a reproducible issue, follow the [reporting guidance](../CONTRIBUTING.md) and include the first unexpected state or display reading.
