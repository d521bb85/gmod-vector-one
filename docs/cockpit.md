# Cockpit and rendering

[Pilot guide](pilot.md) · [System architecture](design.md) · [Flight guidance](guidance.md) · [Validation](testing.md)

The left side of the central console answers a different question in each phase. Where can I land? Is the ship ready? Is it following the plan? How close is it to the site? The windscreen keeps speed and attitude in view through these changes. The right column shows the world from three fixed points on the hull.

## Cabin geometry

[structure.lua](../lua/vectorone/structure.lua) builds the shell, window, seat, rails and instrument housings in body coordinates. It caches the meshes and transforms moving assemblies at draw time. The Nova seat sets the player pose with a 7.5° recline. The modeled cushion and backrest fit that pose. Player models with different proportions can intersect the trim.

The skin, floor, ceiling and end caps share the same vertices at each circular seam. The window and hatch builders offset the straight sides of each opening before rounding the corners. The glass, inner seal and visibility test use the same curved perimeter.

The pilot camera sits at `(−6.3, 0, 60)` SU, looking 8° down. A 9 SU near clip keeps the camera clear of the head. The field of view starts at 84° in Source's 4:3 convention and expands on narrow viewports. The pilot can look around independently of the flight computer.

A single 1338 × 492 surface sits on the cockpit centerline at 0.0238 SU per pixel. The navigation area occupies the left 1008 pixels. A six-pixel divider separates it from three 324 × 162 camera images with three-pixel gaps. Both regions share one frame and one 3D2D transform. Only the navigation area accepts input.

The base bolts to the floor beyond the footrest. Two 16.8 SU links join the base pivot to the back of the display. Their elbow lies on the perpendicular bisector of the line between the pivots. Selecting the forward solution folds the arm toward the hull, clear of the pilot's legs.

| State | Depth along sight line | Center below sight line | Window height covered at center |
| --- | ---: | ---: | ---: |
| Planning, countdown and report | 24 SU | 8.67 SU | 33.7% |
| Liftoff through settling | 30.4 SU | 12.84 SU | 22.0% |

The console eases between positions over 0.72 s. With the seat empty, the arm parks the display below the sight line over 0.78 s. The illuminated face, frame and input projection move together.

![Central console in planning position with the terrain chart on the left and live cameras on the right](images/navigation.png)

The hatch moves outward by 4.1 SU to clear the seal, then slides around the shell through 54° on two rails. Four telescoping links connect the rigid panel to the rails. Full travel takes 0.74 s. Reversing the motion retraces the same path.

Each leg has a telescoping beam, an actuator and a folding brace on separate parts of the hinge pin. The brace root follows the radius of the belly at its current height. On deployment the rail extends through the collar toward its individual trim setting. Once the contact plate is fitted, the rendered hinge and sole follow its actual position and rotation. The last trim blends out during folding.

## From the mouse to world coordinates

[cockpit.lua](../lua/vectorone/cockpit.lua) projects all four corners of the navigation face into the viewport. An invalid projection disables input. At a horizontal fraction `t` across the projected panel, the top and bottom edges give the vertical fraction. The horizontal calculation accounts for the projected depth of each edge. At the centered pilot position both depths are equal, so `u = t`.

```text
u = t × leftDepth / ((1 − t) × rightDepth + t × leftDepth)
x = 1008 × u
y = 492 × (mouseY − top) / (bottom − top)
```

The chart occupies the upper 408 pixels. The remaining 84 pixels hold the controls. For chart center `(cx, cy)` and vertical span `s` in SU, both axes have the same scale.

```text
worldX = cx + (x − 504) × s / 408
worldY = cy − (y − 204) × s / 408
```

The minus sign puts north at the top. The minimum span is 360 SU. The maximum accommodates both map dimensions at the chart's aspect ratio. Center limits keep the view tied to the surveyed world.

1. Pressing the left button on terrain stores the chart position, the physical mouse position and the world point under the pointer.
2. Travel of at least five viewport pixels, leaving the chart or using the wheel turns the gesture into a drag. Panning keeps the stored point under the pointer as far as the map limits allow.
3. Releasing a click submits the original point. Releasing a drag only ends capture, even over **Launch**. Losing focus, opening a menu or entering free look interrupts the gesture.
4. Wheel input uses the difference between successive [analog readings](https://wiki.facepunch.com/gmod/input.GetAnalogValue), limited to eight steps in either direction. A step changes magnification by a factor of 1.22 around the pointer. The buttons use 1.65 around the chart center. Weapon selection is suppressed while zooming on the chart.

Only a destination selection sends coordinates to the server. Panning, zooming and centering happen locally.

## Drawing an interactive chart

The client uses [shared terrain queries](../lua/vectorone/terrain.lua) to frame the local survey. It samples vertical columns through solid brushes, water and windows. Elevation, surface normal, material and changes in height determine the cell color. Water appears blue. The server separately checks the actual footprint and route, including obstacles that may be absent from the chart.

The client keeps a 64 × 64 overview and two 1024 × 512 render targets. While the view moves, the last completed image follows its world coordinates and the overview fills exposed edges. After 75 ms without a change, a 63 × 26 preview builds in the back buffer. A completed preview becomes the front buffer and is refined to 252 × 102 samples. The initial preview can finish during a drag.

A pass processes up to eight rows, checking a 1.6 ms time budget between rows. A single expensive row can exceed the budget. Work stops once refinement finishes. Canceling a countdown preserves the chart. Returning from a flight starts a survey at the landing site.

The route uses the true projected capsule and site coordinates. A signed `v1_bend` deflects the line for a detour. The renderer clips the line and marker geometry to the chart rectangle before drawing the controls. A segment can cross the entire chart with both endpoints offscreen. Each marker disappears when its center goes outside. The amber request marker appears when its separation from the accepted point exceeds three chart pixels in the sum of the two axes.

## Display states and telemetry

The server publishes readings on the root entity every 80 ms. The client also reads its pose and velocity directly. A view change follows the server phase, with the landing report taking precedence in `READY` until dismissed.

| View | Data and behavior |
| --- | --- |
| Terrain | `v1_wanted` is the request, `v1_goal` is the accepted destination and `v1_planned` authorizes the route. The footer shows range, slope from 1° up, or the rejection reason. An adjusted site gives displacement priority over slope. |
| Countdown | `v1_count` drives the central clock. `v1_time` schedules the checks. **Cancel** sends the active trip number. |
| Profile | `v1_start`, `v1_peak` and `v1_chart` define the reference. `v1_profile` advances the solid stroke. The body position drives the ship symbol. `v1_powered` and `v1_early` select the stage names. `v1_trim` indicates course correction. |
| Alignment | `CAPTURE`, `LAND` and `SETTLE` show horizontal error and velocity in cabin axes, sink rate and gear state. The four gauges show signed vertical trim in centimeters. A filled ring means the corresponding physical shoe is within ground contact tolerance. The counter shows the number of supported shoes. |
| Fault | The panel shows the interruption reason and holds progress. |
| Report | `v1_report` identifies a completed trip. **Next Flight** dismisses that result locally and reveals the chart. A launch still requires a destination. |

During countdown, the checks become eligible at 0.55, 1.45 and 2.35 s. The first requires a closed hatch, the second a chosen site with profile data, and the third eight jets and deployed gear. Each check waits for the preceding check to pass. The server independently rechecks launch conditions and the route at expiry.

### Engine activity

![Ascent with all four main engines firing and a set of opposing RCS pulses](images/engine-status.png)

The flight header uses a top view with the nose up. **MAIN** places the bells at front left, rear left, rear right and front right in channel order. A filled amber disc shows positive thrust. An amber dash denotes reverse thrust during attitude control. An empty ring is idle. The eight sectors of **RCS** identify the active exhaust outlets of the four reversible maneuvering jets. The arrow marks the nose.

The server samples the commands sent to Wiremod, after deadband and saturation. Each pair of bits in `v1_firing` describes one channel, starting at the least significant bits. Zero is idle, one is positive and two is negative. A main engine reports its current command or, if idle, its strongest pulse since the previous sample. Maneuvering jets report the strongest signed command in that interval, matching the exterior gas effects. A short pulse can therefore stay visible for one sample. The indicators show which thrusters received a command. Countdown, ready and fault states clear the signals.

### Profile and landing sight

[flightdata.lua](../lua/vectorone/flightdata.lua) samples a reference once per fit. It encodes 33 pairs in 198 digits. Each pair uses three digits each for normalized ground track and height above the lower endpoint (0–999). Sample indices 0, 12, 25 and 32 retain release, apex, braking and the end of the reference. Decoding validates length and digits and caches the result.

The server maps elapsed reference time to a fractional sample index, starting at −1 for liftoff. This distinguishes consecutive points with identical ground range. The client smooths the index and ignores backwards updates within a trip. A new trip or reference resets the cursor. The dash pattern stays anchored to the reference vertices as the solid portion grows.

Solid and dashed strokes distinguish elapsed and remaining path. The ship symbol uses measured position and inclination. The time estimate combines the remaining reference duration with a landing allowance of 1.72–2.50 s based on the surveyed slope. Under terminal control it uses the longer of a height-based descent estimate and the horizontal range divided by 240 SU/s. The plot is a side view, so a lateral detour also needs the plan view to show its shape. On final approach the sight centers on the active site, including a diversion. It remains usable when the target passes below the windscreen.

### Time-scaled progress

[timeline.lua](../lua/vectorone/timeline.lua) distinguishes the event that the controller has reached from the distance the cursor has traveled. Seven events divide an 872-pixel rail into six intervals.

| Event | Predicted time from liftoff | Confirmed by |
| --- | --- | --- |
| Liftoff | 0 | `LIFT` |
| Ascent | Upright climb duration | `BOOST` or `PITCH` |
| Coast / Cruise | Release + burn duration | `COAST` |
| Flip / Turn / Descent | Release + turn or descent start | `FLIP` |
| Braking | Release + brake start | `BRAKE` |
| Approach | Release + reference duration | `CAPTURE` or `LAND` |
| Touchdown | Approach + 1.72, 2.02 or 2.50 s by slope | First `SETTLE` |

Each transition records the actual airborne time once. A late release shifts the remaining estimates. Early capture collapses skipped intervals. The predicted finish stays ahead of elapsed time until contact. An interval lasting `d` seconds in a flight of duration `T` receives `872 × d / T` pixels. Captions alternate between two rows and move apart independently of the event marks.

`v1_timeline` carries `trip:mode:progress:seconds:skip` in one string. Modes are `idle`, `count`, `flight`, `done` and `fault`. Progress uses 10,000 units per interval. With an active schedule, seven more fields give elapsed milliseconds and six cumulative event times in milliseconds.

The client rejects stale samples and smooths changes in event placement separately from cursor motion. It preserves the greatest progress reached within a trip and limits catch-up speed. Only an accepted countdown advances the trip number. A diversion or a bounce cannot restart the animation. Skipped events stay unlit and a fault freezes the cursor. First contact completes the timeline. Stable support determines when the report appears.

### Landing record

The report contains ten space-separated fields. The trip number and outcome precede eight values in display order.

| Value | Unit | Meaning |
| --- | --- | --- |
| Flight time | s | Liftoff to the contact that led to a stable landing. |
| Ground track | m | Accumulated horizontal travel. |
| Apex rise | m | Maximum height relative to departure. |
| Top speed | m/s | Peak magnitude of three-dimensional velocity. |
| Max tilt | ° | Largest deviation from upright. |
| Max cross track | m | Largest lateral tracking error recorded during guidance. |
| Touchdown V/S | m/s | Absolute vertical speed at the accepted contact. |
| Final offset | cm | Horizontal separation from the active site at settling. |

`RETURNED` takes precedence for a return to launch. A diversion or a site shift over 5 SU yields `ADJUSTED`. Other landings are `NOMINAL`. A malformed record is ignored.

## Windscreen projection

The combiner shows altitude above ground, ground speed, vertical speed, compass heading, pitch and roll. The target has a separate line-of-sight test. With an active destination in flight, the ray from the pilot eye must point forward, cross the curved glass and project into the viewport. The occlusion check covers the entire console, including the camera column and bezel. A visibility trace ends 1 SU above the site to avoid hitting the landing surface itself. Failed tests hide both the marker and its range. They reappear when the ray clears.

## Exterior cameras and engine effects

[cameras.lua](../lua/vectorone/cameras.lua) transforms each lens from the body frame on every capture. The images therefore follow roll and pitch. Each lens owns a 512 × 256 texture.

| Lens | Local origin in SU | Field of view | Framing |
| --- | --- | ---: | --- |
| Nose | `(0, 0, 110)` | 118° | Along local +Z, ahead of the nose. |
| Engines | `(−46, 0, −16.5)` | 108° | Down past two engine bells and their plumes. |
| Starboard | `(−66, 0, 10)` | 96° | Across the right side of the hull and landing gear. |

Only the local pilot requests captures. The scheduler rotates through lenses, with at most one extra world render per frame. The aggregate target is 36 captures/s in `READY` and 90 otherwise, or about 12 and 30 updates/s per lens when the frame rate permits. Opening the game menu pauses captures. Leaving the seat stops them. A fresh session clears the ready flags to prevent stale views.

Each [render.RenderView](https://wiki.facepunch.com/gmod/render.RenderView) call suppresses the HUD, viewmodel, monitors and post-processing. A guard prevents recursion through the cockpit and chart passes. A protected call restores the render target and clears the guard on failure.

The server sends the accepted terrain angle in `v1_slope` and the four vertical offsets in `v1_leg1` through `v1_leg4` (SU, positive upward). The display reverses the sign to show positive extension. The low four bits of `v1_contacts` run from front left to rear left, rear right and front right. These measurements update independently of the visual fold animation.

The server rounds main levels (`v1_main1` through `v1_main4`) and signed lateral levels (`v1_rcs5` through `v1_rcs8`) to steps of 1/256. Only positive main commands produce a hot plume. The sign of a lateral command selects one of two outlets. The server preserves the strongest steering pulse between samples so short gas jets remain visible. Meshes, light, glass, shadows and plume effects have no authority over the physics.

[Check the displays in game](testing.md) · [Trace the server state](design.md)
