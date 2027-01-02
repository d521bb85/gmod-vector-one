# Pilot guide

[Install Vector One](../README.md) · [Flight guidance](guidance.md) · [Cockpit internals](cockpit.md)

## Choose a launch site

Use an open field or a broad roof for a first flight. Leave room both overhead and around the feet. A garage can have enough space to park the capsule while leaving too little room to launch.

Use `!v1` in chat or `vone_spawn` in the console. The search starts in front of you, near your floor. One capsule is available at a time. Summoning another replaces the parked or faulted vehicle when the spawn search succeeds. The command is unavailable while you are seated or the vehicle is in flight.

Approach the side hatch and face the cabin. Press **E** to board. The pilot looks forward through the windscreen. The hatch closes and a single wide display rises toward you. Use the controls on the left. The right column shows three live cameras.

![Boarding hatch with its rails and the pilot seat](images/hatch.jpg)

## Select a destination

The terrain chart is north-up. The arrow shows the capsule's position and heading. The white ring marks the site the computer has accepted. If the requested point is unsuitable, an amber mark and a short connector can show the change. **Range** measures horizontal distance to the accepted site. **Shift** measures how far that site lies from your request.

| Input | Effect |
| --- | --- |
| Left click on the chart | Request a landing site on release. |
| Hold the left button and drag | Move the chart. Releasing after a drag leaves the destination unchanged. |
| Wheel over the chart | Zoom around the point under the cursor. |
| **+** and **−** | Zoom around the center of the chart. |
| Right click | Move the point under the pointer to the center. |
| Crosshair button | Center on the accepted site, or on the capsule if there is no route. |
| **Left Alt** and mouse | Look around. Release **Left Alt** to resume console input. |

Panning can move one or both markers off the display. The part of the route that crosses the chart stays visible. Zoom out to see both endpoints. A curved line means the planned path passes to one side of an obstruction.

Choose a dry, continuous slope of up to 12°. The computer checks the space around each foot and the overhead clearance. A ledge, a step or a hole can make a shallow site unsuitable. On a direct selection the footer gives the slope when it reaches 1°. On a displaced selection it shows **Shift** instead.

The chart picks a surface from above. At a bridge, roof or stacked roadway, the same point can cover several levels. You cannot choose a floor by height. Try a nearby exposed surface if the computer picks the wrong level.

## Confirm and launch

Check the white ring before pressing **Launch**. The countdown shows **Hatch sealed**, **Guidance locked** and **Systems ready** in sequence. **Cancel** keeps the selected route. Exiting the seat before the deadline also cancels the countdown.

The computer checks the site again at launch. If the accepted point moves, inspect the new marker and press **Launch** again to confirm it. Remain seated through touchdown. Leaving the seat in flight does not stop the autopilot.

## Read the flight

The capsule lifts vertically while turning and retracting its gear. The display lowers and moves away to clear more of the windscreen. The profile on the left shows the planned path and the actual vehicle. **Coast** and **Flip** describe a ballistic arc. **Cruise** and **Turn** describe a powered crossing. The spacing of events on the timeline reflects their duration. The clock counts from liftoff.

On a steep drop the ship may cross the roof during ascent and enter **Descent** before the landing burn. **Ground Range** can reach zero while the capsule is still moving down. **Rel Alt** shows the signed height of the landing datum above the destination. A negative reading means the destination is higher. **Apex Rise** is the planned height gain above launch.

![Descent from a rooftop with 4.6 m of horizontal range and 282.3 m of height remaining](images/roof-descent.png)

| Instrument | What it tells you |
| --- | --- |
| **ALT AGL** | Height above the surface directly below the capsule. It can change abruptly when the capsule crosses a roof edge. |
| **GROUND** and **V/S** | Horizontal speed and signed vertical speed. Negative vertical speed indicates descent. |
| Heading, pitch and roll | Compass direction and attitude. The heading is measured clockwise from north. |
| Windscreen target | Line of sight to the accepted point. The marker disappears outside the glass, behind an obstruction or under the vehicle. |
| **MAIN** | Four bells seen from above, with the nose up. A filled amber circle means forward thrust, a dash means a reverse pulse for attitude control and a dark ring means idle. |
| **RCS** | The reaction control system has four reversible thrusters. Cyan sectors show the active exhaust ports. The capsule pushes in the opposite direction. |
| **NOSE** | The view along the capsule's upward axis. An upright vehicle usually sees sky. |
| **ENGINES** | Ground and exhaust past the main nozzles. The plume responds to thrust. |
| **STARBOARD** | The right side of the capsule, the horizon and the landing leg. |

On approach, the left side of the console changes to **Alignment**. The center is the target and the moving arrow is the capsule. The blue line shows horizontal motion relative to the cabin. **Offset** is horizontal distance to the target, **Sink Rate** is downward speed and **Drift** is horizontal speed. **Slope** is the grade under the vehicle at the accepted site.

The four **Leg Trim** gauges follow the feet as seen from above, with the nose direction at the top. A positive value means the foot extends farther down. A negative value means it retracts. Each circle fills when its shoe reaches the ground. **Contact 4 / 4** means all four are within contact tolerance. Wait for the flight report before leaving.

| Slope | Approach |
| --- | --- |
| 0–3° | Standard descent with individual shoe adjustment. |
| Above 3° through 7° | **Leveling** slows the descent and checks alignment. |
| Above 7° through 12° | **Precision** uses a gentler descent and tighter terrain tolerances. |
| Above 12° | The computer searches nearby for a suitable alternative. |

![Approach to an 11.9 degree slope with one active maneuvering outlet](images/slope-instruments.png)

## Respond to a message

| Message | What to do |
| --- | --- |
| **Plotting route** | Wait for the latest selection. A rapid series of clicks leaves the last point queued. |
| **Outside map limits** or **Pick a more distant site** | Choose a point inside the map, at least 4.1 m away horizontally. |
| **Water at target**, **Slope too steep**, **Uneven ground** or **No solid ground** | Choose a larger dry area with less variation in height. |
| **Footing unsafe** or **Gear travel limit** | Move the target away from edges or pick a more uniform slope. |
| **Site obstructed**, **Approach blocked** or **No safe landing site** | Move away from walls, props, ledges or cover. The whole approach and footprint need clearance. |
| **Low ceiling** or **Liftoff blocked** | Clear the space above the capsule or summon it outdoors. |
| **No clear arc** | Try a point on the near side of the obstacle or a launch site with more headroom. The route search has limits on time, curvature and clearance. |
| **Site changed. Confirm** | Review the accepted point. Launch again only if it is suitable. |
| **Vehicle frozen**, **Check vehicle**, **Check thrusters** or **Check landing gear** | Let the vehicle settle. Check Wiremod and replace a damaged or frozen craft with `!v1`. |
| **Correcting course** | The controller is compensating for a disturbance. Watch the actual position relative to the profile. |
| **Site adjusted** or **Return to launch** | Check the active destination. The controller is targeting a substitute site or attempting to return. |
| **Flight interrupted** | A fault has cut thrust. The capsule cannot resume that flight. Once outside, use `vone_remove` or summon a replacement. |

## Read the landing report

**Touchdown** indicates initial contact. Wait for **Landed** before exiting. The autopilot can resume its approach if the craft bounces.

The result is **Flight complete**, **Adjusted landing site** or **Returned to launch**. Flight time ends at the contact that led to a stable landing. Ground track accumulates horizontal travel. Apex rise is relative to launch elevation. Top speed includes vertical motion. Max tilt is the largest angle from upright. Max cross track measures sideways error during route tracking. Touchdown V/S is the magnitude of vertical speed at contact. Final offset measures horizontal error from the accepted site, including any diversion.

The console rises toward you when the report appears. **Next Flight** closes the report and opens the chart at your new location. There is no refueling step.
