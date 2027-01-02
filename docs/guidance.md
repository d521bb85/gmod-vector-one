# Flight guidance

[Architecture](design.md) · [Pilot guide](pilot.md) · [Validation](testing.md)

The planner answers two questions in order. Can the capsule stand at the destination? Can it fly there within its control and clearance limits? A suitable floor can still be unreachable. The controller also has to deal with motion that the planner could not predict.

All distances in the equations use Source units (SU). Time uses seconds. The solver takes `g` from the magnitude of the downward component of game gravity and accepts 300–900 SU/s². Horizontal distance `d` is the length of the straight line between the launch and accepted landing coordinates in the XY plane.

## Survey the airspace

[Terrain queries](../lua/vectorone/terrain.lua) start from the world model bounds. Each usable axis gains a 64 SU margin, clipped to ±16,383. An invalid axis falls back to that range. The world can include a separate miniature skybox. An upward brush trace from the craft finds the ceiling of the room it occupies.

The survey starts 8 SU below that ceiling. At each requested XY coordinate, a downward trace selects a surface. If it hits sky or starts in solid geometry, the survey probes upward from vehicle elevation in that column. It retries below a lower ceiling when there is a usable layer there. This gives one surface per coordinate and cannot distinguish every floor of a multilevel building.

Spawn placement starts 240 SU ahead of the player and searches out to 648 SU in 36 SU rings. It traces from 80 SU above the player's position to favor the local floor. It excludes points within 127 horizontal SU, more than 850 SU away in three dimensions or more than 78 SU above the player. A point with at least 900 SU of headroom takes priority. A location with room to park can still fail the flight checks.

## Resolve the landing footprint

The server filters out the craft's own parts. [Flight control](../lua/vectorone/flight.lua) runs world traces and [landing gear](../lua/vectorone/landinggear.lua) fits the surface and computes the stance.

1. Require a world hit, a dry center and at least 174 SU of approach height. Reject sky, solid starts, water at the hit or 2 SU above it, and local normals steeper than 16° at any sample.
2. Fit a plane to 16 equally spaced samples on a 103 SU radius. The mean is the intercept. Projecting the sampled heights onto the ring's X and Y directions gives the two gradient components. Reject a fitted slope above 12°. Check the center, the outer ring, eight inner points at radius 49 and the four shoe centers against this plane. Maximum residual is 2.4 SU, reduced to 1.65 SU above 7°.
3. Orient the feet at the expected touchdown heading. Each sole center is 98 SU from the axis. Sample all four corners around each center and compare their heights with its local tangent plane. Maximum deviation is 0.7 SU, reduced to 0.45 SU above 7°. The highest positive deviation adds clearance to that foot.
4. Raise the datum by `max(0, 103 × tan(slope) − 14)` SU. Fit each plate to its own local normal and allow up to 31 SU of extension or 16 SU of retraction. The fuselage targets an upright attitude.
5. Sweep the approach with a half-width of 105 SU. Over sloping terrain the last section uses a five-by-five grid of smaller columns that end above the fitted surface. Check the handoff volume 126 SU above the datum with a half-width of 112 SU and vertical bounds of −35 and +122 SU.

The search tests the requested point first, then rings 36 SU apart out to 720 SU. Each ring has `max(1, ceil(0.145 × radius))` samples. The first passing sample wins. A site with less than 160 SU of horizontal range is too close. The search approximates a nearby landing site and does not optimize the choice of site and route together.

## Plan departure and altitude

The initial headroom check requires 503 SU. The predicted climb also needs an unobstructed shaft extending 104 SU horizontally in each direction and up to 132 SU above the body center. The lower limit normally sits 34 SU below the center and rises to clear the uphill edge of the fitted plane.

Let `z0` be the departure elevation, `zr` the predicted release elevation, `zg` the goal elevation and `top` the local ceiling. The preferred peak and permitted interval are

```text
preferred = max(z0 + 112, zg) + clamp(427 + 0.29 d, 522, 2940)
lower     = max(zr + 201, zg + 241)
upper     = top − 190
```

An empty interval rules out the flight. The search starts with the preferred peak clipped to the interval. It samples up to 15 higher peaks and six lower peaks. On routes of at least 10,000 SU, a transition from an infeasible direct ballistic solution to a feasible higher one triggers six bisection steps. This refines the motion solution before collision testing.

## Generate reference paths

[The trajectory solver](../lua/vectorone/trajectory.lua) evaluates position, velocity and acceleration at the same time. Every route starts at release with the upward speed carried out of the climb. It aims to reach the destination XY coordinates **76 SU above the site**, with zero horizontal velocity and a downward speed of 135 SU/s. From there, live feedback controls the landing.

### Ballistic arc

A powered climb builds vertical and horizontal velocity. During the free portion, nominal vertical acceleration is `−g` and nominal horizontal acceleration is zero. A retrograde burn removes horizontal speed and limits the descent rate.

The solver fits the descent backward from the terminal conditions. It then fits the climb using the release speed and the requested peak. The thrust transitions use the cubic function `S(x) = x²(3 − 2x)` with the input clamped to [0, 1]. Integrating each acceleration transition twice gives velocity and displacement. The displacement includes a correction of `w² / 10` for a unit transition with half-width `w`.

The nominal pitch transition is centered 0.40 s after release with a half-width of 0.22 s. Variants add 0.75 or 1.65 s of upright acceleration. This lets the vehicle clear a nearby ridge before gaining much horizontal speed. Up to 16 fits adjust the rise duration in 0.07 s steps. Horizontal acceleration must stay below 1,100 SU/s², braking demand at or below 1,190 SU/s² and initial pitch below 93% of the planned forward tilt limit.

### Powered crossing

Independent velocity profiles cover the vertical climb, horizontal traverse and vertical descent. A ramp changes speed by `Δv` in `1.5 × |Δv| / a` seconds at peak acceleration `a`. Its mean speed is the average of its endpoints. Unused distance becomes a constant-speed segment.

The horizontal motion starts after `0.20 + departure × climbTime` seconds. It finishes `0.30 + approach × descentTime` seconds before the end. The planner tests fraction pairs (0, 0), (0.55, 0), (0, 0.55) and (1, 1). The total duration must accommodate both axes. If vertical travel needs longer, horizontal motion stretches to match. If horizontal travel needs longer, the capsule can hold altitude between climb and descent.

### Speed and braking distance

The speed limits vary continuously with range. The powered speed increase is constrained by the horizontal air load and the space available for both ramps.

```text
rangeSpeed     = 1640 + 300 S((d − 10000) / 32000)
cruiseLimit    = min(rangeSpeed, max(1640, sqrt(5000 × 1.26 × g)))
ballisticLimit = max(cruiseLimit, 1730 + 0.4 × (cruiseLimit − 1640))
a              = min(0.84 × g, 590)
poweredLimit   = min(cruiseLimit, 0.84 × sqrt(a × d / 1.5))
```

At `g = 600`, the powered cruise limit rises from 41.7 to 49.3 m/s over approximately 254–1,067 m. Each horizontal ramp from or to rest uses `0.75 × speed² / a` SU before retiming. At 504 SU/s² this reserves about 102 m to brake from 1,640 SU/s and 142 m from 1,940 SU/s. The short-route limit leaves at least 29% of the horizontal distance between ramps. The planner also considers a 1,640 SU/s speed cap if the fitted traverse permits more than 1,641 SU/s. Different ramp lengths can change which paths clear a building.

### Lateral detours

At the first, highest and last sampled peaks, the planner tests both signs of a lateral offset. The available magnitudes are 320, 860, 1,780 and 3,200 SU, up to 45% of range. With `q` equal to the along-track fraction and `B` equal to the signed midpoint offset, cross-track displacement is `4 B q (1 − q)`. Its derivatives contribute to the velocity and acceleration demands. The solver lengthens the traverse to limit lateral acceleration and combined speed.

### Rank and sweep

[The planner](../lua/vectorone/planner.lua) rejects references longer than 40 s to leave time for lift and landing. It ranks the remaining candidates by the sum of these costs.

| Term | Cost |
| --- | --- |
| Duration | Seconds from release to terminal approach |
| Excess peak height | 0.00032 per SU above the preferred peak |
| Reduced peak height | 0.0015 per SU below the preferred peak |
| Powered flight | 0.8 plus 7.5% of reference duration |
| Lateral bend | 0.6 plus absolute midpoint offset divided by 1,100 |

Generation order breaks ties. The server sweeps the body between samples separated by at most 0.12 s. The hull extends 35 SU below and 122 above its center. Its horizontal half-width is 106 SU for segments ending before 0.42 s and 112 thereafter. A collision, solid start or center outside the world rejects the path. On the next candidate, the server checks the corresponding blocked interval first. It still tests every segment of an accepted route.

The first clear candidate wins. **No clear arc** means this finite search found no acceptable path. A corridor requiring several turns can lie outside the search space.

## Fly the reference

### Upright climb and release

Two simultaneous smooth ramps add 90 SU/s over 0.40 s and 50 SU/s over the full climb. Yaw begins at 0.18 s and follows the shortest signed turn. For a heading change of `θ` degrees, the yaw duration is `max(0.88, |θ| / 145 + 0.40)`. The planned climb lasts at least 1.18 s and extends to 0.075 s beyond the end of yaw when necessary.

The feet start folding after 9 SU of clearance. The controller waits for 0.75 s of leg travel and 0.075 s of margin. Release also requires the planned climb time, at least 112 SU of rise, upward speed above 65 SU/s, tilt below 5°, heading error below 4°, yaw rate below 24°/s, lateral displacement below 27 SU and lateral speed below 45 SU/s.

The vehicle keeps climbing while it corrects alignment. A delay over 0.035 s, height error over 8 SU or vertical speed error over 18 SU/s triggers a new fit from measured height and upward velocity. If fitting fails or the climb exceeds its allowance by 1.65 s, the controller attempts to land back at launch.

![Ascent with stowed legs and main engines firing](images/ascent.jpg)

### Feedback and attitude

Each physics tick samples the path at the elapsed reference time. Let `e` be desired position minus measured position and `dv` the corresponding velocity error. The controller adds a limited correction to the reference acceleration.

| Component | Free ballistic coast | Other reference tracking |
| --- | --- | --- |
| Horizontal | Limit the magnitude of `5.2 e + 3.9 dv` to 315 SU/s² | Multiply the same expression by 1.35 and limit it to 485 SU/s² |
| Vertical | Clamp `5.2 e + 4.2 dv` to [−125, 550] SU/s² | Clamp it to [−460, 550] SU/s² |

During free coast the controller ignores horizontal errors below 3 SU when velocity error is also below 4 SU/s. Cross-track displacement above 18 SU, horizontal speed error above 80 SU/s or vertical speed error above 105 SU/s triggers a correction indication. A disturbance normally changes motor demand while the reference clock continues.

Attitude looks 0.18 s ahead. A ballistic route pitches toward the destination, turns through vertical near the apex, leans against the motion and comes upright as braking ends. A powered crossing aims the main engines to supply vertical support and the horizontal demand from acceleration and air resistance. A bend also commands bank.

The powered model applies horizontal resistance opposite actual horizontal velocity, with magnitude `min(speed² / 5000, 1.30 g)`. Each welded mass receives its share of the [impulse](https://wiki.facepunch.com/gmod/PhysObj:ApplyForceCenter) over the [physics tick](https://wiki.facepunch.com/gmod/engine.TickInterval), limiting the moment that a force on the root alone would create. The jets compensate for this resistance. The model is inactive during upright climb, ballistic flight and terminal control.

At constant speed and `g = 600`, the predicted pitch is about 41.9° at 1,640 SU/s and 51.4° at 1,940 SU/s. The forward limit is 56°. The model omits wind, vertical drag and atmospheric density changes.

### Allocate thrust

The mixer adds gravity compensation, converts the desired force to body coordinates and accounts for the mass of fitted plates. It compares the desired up vector with the body axis and damps measured angular rates. The heading loop combines yaw error with the turn rate from the climb program.

The four main thrusters sit 29 SU from the axis at azimuths of 45°, 135°, 225° and 315°. Equal commands produce axial thrust. Differential commands supply pitch and roll. Two lateral pairs act along local X and Y. Common input within a pair translates the craft and opposing input creates yaw. The mixer reserves yaw authority before allocating the remaining lateral force.

The nominal force scales are 145,000 per main unit and 41,000 per side unit. The mixer clamps each Wire input to [−1, 1] and zeros magnitudes below 0.0105. The main collective permits small reverse commands for attitude control. The flight body moves through physics, so a saturated jet or collision can produce real tracking error.

## Approach, diversion and touchdown

After the reference apex, while the vehicle is more than 28 SU above its target, the controller rechecks the approach roughly every 0.26 s. A blocked site or a height change greater than 8 SU triggers a search within 900 SU of the request. If that search fails, the controller attempts to return to the launch site.

For a small diversion, the tracker blends the endpoint displacement into the reference. A horizontal change over 385 SU, vertical change over 140 SU or remaining height below 190 SU switches to terminal control. Low clearance or insufficient braking distance on descent can also trigger early capture.

The struts start extending during braking. The nominal delay is 46% of the braking interval, bounded to allow time for the mechanical stroke. Powered crossings also wait until the last 1.65 s of the reference. An early transition to terminal control commands deployment immediately.

In terminal control, the controller limits horizontal speed as a function of distance. It can slow descent or climb to regain alignment. Below 90 SU, nominal descent speed follows `clamp(1.52 × height + 5, 5, 135)` SU/s. The controller treats the craft as aligned when horizontal error is below 38 SU and drift below 62 SU/s. It commands an upright attitude near the ground.

Above 3° of grade and below 50 SU, descent is limited to `1.36 × max(height, 0) + 3.8` SU/s. Above 7° the limit becomes `1.08 × max(height, 0) + 2.8` SU/s. The controller can hold or climb toward 22 SU until horizontal error is within 5 SU, drift within 12 SU/s, tilt within 3° and heading error within 2°. The timeline budgets 1.72, 2.02 or 2.50 seconds for the three approach modes and replaces estimates with measured events.

| Condition | Response |
| --- | --- |
| Gear commanded down, terminal control, height below 110 SU, vertical speed magnitude below 155 SU/s and tilt below 14° | Fit the four collision plates. |
| Landing state with four plates, height below 8 SU, vertical speed magnitude below 13 SU/s, drift below 14 SU/s and tilt below 5° | Begin load transfer when the lowest clearance reaches 0.34 SU and a shoe is supported. A contact bit uses the vertical separation from the physical sole center to the world, between −1.6 and +0.85 SU. |
| First qualifying contact | Record time and vertical speed. Taper main thrust over 0.38 s with vertical damping. Retain at least 12% of hover support until all four feet have held for 0.22 s with tilt below 3°, height below 7 SU, horizontal speed below 3 SU/s and vertical speed magnitude below 8 SU/s. |
| Height above 9 SU, upward speed above 26 SU/s, drift above 25 SU/s or tilt above 7° during settling | Reenter capture and take new measurements at the next contact. |
| At least one second since contact and 0.45 s under full weight with four supported feet, height below 7 SU, both speed magnitudes below 3 SU/s and tilt below 3° | Finalize the landing report and enter `READY`. If unstable after two seconds, climb above 34 SU and check the approach again. |

![Vertical approach with the four struts deployed](images/landing.jpg)

## Limits of recovery

Clearance sweeps test the planned route against the geometry present at planning time. An object can move into the path later. A large impact can exceed control authority. A diversion or return attempt has no guarantee of a clear route back.

A missing thruster in flight, tilt over 78°, airborne time over 47 s or departure through the vertical world bounds cuts the remaining thrust and enters `FAULT`. There is no reserve propulsion, fuel depletion or structural damage simulation. These limits describe the game controller.

[Flight measurements and test cases](testing.md) · [Display behavior during recovery](cockpit.md)
