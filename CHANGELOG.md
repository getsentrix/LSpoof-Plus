# LSpoof+ v2.0.0 — Changes since v1.2.10

This is the full list of new features and core changes from the last public version, **v1.2.10**, to this release. The public version number is **v2.0.0**. It contains the finished v2 line (tested through the v2.5.x betas).

- Built on macOS with Xcode's iphoneos SDK, arm64, iOS 14.0+, 16 KB segment alignment, ad-hoc signed.
- SHA256: `d506ee12b19a14c66b76b00b7eefe195dbdd355c464be4ac429622ae283dc61b`
- VirusTotal: https://www.virustotal.com/gui/file-analysis/Y2VkOWZkZWI5NTgzNWRhMTBlOWQ3MTM3YjEyOGY3NWM6MTc5ODMzMTY5Mg==

## Latest additions

- **Native date/time schedule picker**: Schedule Location and Schedule Route now open an iOS sheet with an inline calendar date and time picker, an optional end date and time, and a Repeat Daily switch, instead of minute-count text fields.
- **Route Tools order**: Save Route, Schedule Route, Record Real Route, Draw Direct Path, Import Track or Map Link, Export or Share Route, Keep Moving in Background, Look Up Real Roads, then road toggles when road data is loaded.
- **Freehand paint**: Draw Direct Path now works like MS Paint — drag one finger continuously to paint without lifting, taps no longer add points, strokes are kept when you start a new drag, two-finger drag still pans/zooms the map, and drawing mode stays on until Undo or Done.

---

## Menu and navigation

- Replaced the old single-page layout with an iOS sheet with three tabs: **Location**, **Route**, and **Saved**. The old `+` tab, extra settings grab bag, and duplicate quick slots were removed. Every feature now lives in the tab where you use it.
- Added a **floating status button** on the host app's screen:
  - Tap to open the menu, drag anywhere, throw left or right to tuck into a screen edge, tap a tucked bar to bring it back.
  - Hold for quick actions: Slower, Pause / Resume, Faster, Stop and Hold Here, Resume Saved Route, Apply Last Location, Joystick, Start / Stop Recording, Open LSpoof+, Tuck into Edge, and Turn Off. Only actions that are actually available are shown.
  - Shows current state by tint, a route progress ring, a waiting countdown, and a recording dot. Fades out while the sheet is open and comes back on close.
  - Exposes its state and quick actions to VoiceOver.
  - Can be turned off in Location → Preferences → Floating Button; the 3-finger hold still opens the menu.
- Kept the **3-finger hold** (0.8 s anywhere on screen) to open the menu.
- Sheet uses native iOS detents (medium and large), a grabber, and rounded corners.

## Location tab

- Added a single **master Spoofing switch**. Routes, joystick, floating button quick actions, schedules, and location hooks do nothing unless it is on.
- Removed the hardcoded `37.7749, -122.4194` default location from the store, joystick, and placeholders. With no saved location, LSpoof+ stays off or uses your real GPS. `Keep Last Location` no longer turns on spoofing without a real stored coordinate.
- Map: tap or drag the pin, long-press for extra actions, paste map links or decimal / DMS coordinates, edit Latitude, Longitude, and Altitude with a `+/-` sign toggle, and set compass heading from 0° to 359°. The map now waits until you pause typing before recentering, so it does not jump on every keystroke.
- **GPS Drift**: radius slider from 5 m to 150 m with a live dashed circle on the map, plus Drift Patterns: **Still (exact)**, **Natural drift**, **Orbit**, and **Patrol**. Each saved bookmark can override the drift radius.
- **Disable Spoofing Near Safe Zone**: pick your real GPS or any saved bookmark as the safe zone, set its radius (in your chosen units), and choose whether background auto-return is allowed. When your phone's real GPS enters the circle, spoofing turns off.
- **Preferences**: Units (Automatic, Metric, Imperial), Floating Button on/off, Keep Last Location, Show Real Location, and Light / Dark appearance. Appearance follows the OS correctly and refreshes live without stale cell colors or shadow artifacts.
- **Schedule Location**: timed, daily, start/stop schedules.
- **Save Settings** commits coordinate, altitude, heading, drift, preferences, and safety options together, then closes the sheet.
- Status pill on the map shows live state and can be tapped to stop spoofing.

## Move by Hand / Joystick

- Rebuilt the joystick so it pushes simulated locations to Core Location every 0.25 s while held and keeps the final position on release, with no snap-back.
- Added speed presets: Walk (5 km/h), Jog (8), Run (12), Bike (15), Drive (50), plus a continuous **1–100 km/h speed slider** below the stick. Full deflection moves at exactly the chosen speed, so 1 km/h creeps like a slow walk.
- Added a live HUD above the slider showing `Moving · speed · direction` while held and `Moved distance · waiting for joystick input` after release.
- Lock button and game controller support: L1/R1 steps presets, stick steers, inputs always come from the current knob or controller position (no stale vector after release).
- Opens from both the Location tab and the floating button, even with spoofing off; it shows an explicit "Spoofing off" status and does not move your location until the switch is on.

## Route tab

- **Multi-stop routes**: up to 10 stops between Start and Destination. Tap **Add Stop**, then tap the map to place the numbered stop (no invented midpoint or ocean teleport). Drag its pin or use the search button. Swipe a stop row to delete it.
- **Inline stop settings** (tap a stop to expand): Next Leg Path (Walking, Driving, Direct), Wait Here (Off, 30s, 1m, 3m), and Place Type (None, Gate, Parking Garage with 1–10 floor stepper and clockwise / counterclockwise spiral, Drive-Thru).
- **Clear Route** row below Waypoints resets start, destination, stops, drawn legs, road data, directions, annotations, and checkpoints without touching the master Spoofing switch.
- **Explicit Get Route Directions**: directions no longer run automatically when both pins are set. Tapping Get Route Directions computes Apple Maps directions per leg between stops (skipping drawn Direct legs) and sums the traffic-aware travel time. Stops survive route calculation.
- **Start Route** appears only after directions are ready or a route is imported / drawn. Tapping it enables spoofing and starts the route; no route starts by itself.
- **Route Controls** in one section: live speed, time left (refreshed once a second), Pause / Resume, Stop, Slower, Faster, and Hold Here. Pause and Resume update the button label and icon in place instead of stacking duplicate titles.
- **Transport & Speed**: Walk, Jog, Run, Bike, Drive, or Custom speed field.
- **Motion & Speed**: Smooth Motion, Motion Style (Gentle, Normal, Sporty), Speed Variation with plain-English levels, Synthetic Traffic Lights, Default Stop Wait, and **Finish In…** (including Match Apple Maps Traffic and Replay at Recorded Pace).
- **Route validity gate**: Pause, Resume, Slower / Faster, Hold Here, and Resume Saved Route require a real active route (at least 2 valid non-zero stops). Start Route checks both pins before building a plan.
- **Checkpoints and resume**: saves a checkpoint every 5 seconds while running. After a relaunch, **Resume Saved Route** continues from that spot.
- **Keep Moving in Background** option.

## Drawing and Real Roads

- **Draw Direct Path**: sets the selected leg to Direct and lets you sketch a custom path on the map, with an Undo / Done toolbar and a live teal overlay. Drawn legs are kept when you tap Get Route Directions.
- **Freehand paint**: one finger paints a continuous stroke; two-finger drag still pans and zooms the map.
- **Road snapping**: stroke points are matched to nearby roads through Valhalla `map_snap`. It locks onto a road within 25 m, holds while within 45 m, and releases into freehand paint if your finger goes farther away. Tap-to-add-point still works for precision.
- **Real Roads** (opt-in OpenStreetMap lookup through Valhalla and Overpass): pulls posted speed limits, traffic lights, stop signs, gates, and tunnels into the motion engine. Adds toggles in Route Tools for **Follow Speed Limits**, **Stops at Lights & Signs**, and **Signal Loss in Tunnels**. Synthetic traffic lights are turned off when real-road data is loaded so halts do not double up. Road data is saved with the route archive.
- Ported the road and route engine: `LSRoadMatch`, `LSRoadData`, `LSManoeuvre`, `LSPlaceVisit`, `LSRouteArchive`, `LSRoute`, `LSRouteStore`, `LSRealLocation`, `LSPlaceNames`.

## Saved tab, tracks, and backup

- **Saved Bookmarks**: save the current pin with a name, filter by name with a clear button, edit and reorder in Edit mode, swipe right to Apply and swipe left to Delete, and set a per-bookmark wander radius used by GPS Drift.
- **Saved Routes**: tap to open a saved route in the Route tab.
- **Recent Locations**: last 5 spots with place names resolved in the background.
- **Import / Export**: GPX, TCX, and FIT tracks, Apple / Google / Waze map links, and decimal or DMS coordinates. Export or share any route.
- **Record Real Route**: records your phone's real path independently of spoofing, prompts to name and save it on stop, and loads it ready to replay at the recorded pace.
- **Backup**: export and restore from a file or from the clipboard as JSON.
- **Library location managers** stay on real GPS so real-location recording stays accurate.

## Core Location, hooks, and stability

- **Active manager broadcast**: pushes simulated fixes to Core Location every 1 s while spoofing is on, and every 0.25 s while steering, so host apps like Life360 see changes without waiting for their own polling cadence.
- Stronger Core Location hooks: active manager delivery, `requestLocation`, `kCLErrorLocationUnknown` suppression, valid speed / course accuracy, and synthetic `didUpdateHeading:` callbacks.
- Held locations report speed 0, invalid course, and stationary accuracy, so apps do not show "Driving" while standing still.
- **`LSCrashGuard`**: per-component circuit breakers and `os_log` / `LSpoofPlus-crash.log` logging. A failing optional hook disables itself instead of killing the host app. Launch recovery skips optional hooks for one launch after a guard trips, then clears the marker after 5 healthy seconds.
- Process-wide double-swizzle guard shared across duplicate dylib loads for `CLLocationManager`, `MKUserLocation`, and `UIApplication`.
- Removed the `CMMotionActivityManager` swizzle (it caused uncatchable launch crashes on some apps) and the global `NSSetUncaughtExceptionHandler` override.
- Added bounds checks to route data-source lookups and exception guards with re-entrancy protection around hooks, heading creation, the steering timer, the `sendEvent:` hook, and the 3-finger timer.

## Look, feel, and performance

- Moved to iOS system background and grouped-cell colors with a single light elevation shadow, consistent 16 pt leading and 10 pt vertical padding, 20 pt cards, 18 pt grouped cells, and 12 pt fields and pills.
- **Accessibility**: Dynamic Type, Bold Text, Increase Contrast, VoiceOver labels and actions, and 44 pt touch targets for icon buttons.
- **Reduce Motion** support throughout.
- **Unified motion (`LSPlusMotion`)**: one set of expressive Apple-like spring roles for press, selection, reveal, panel, dismiss, and emphasis. Animated tab and page transitions (map and search-bar height spring together, rows cross-fade), route search unfold / fold, suggestions, row press feedback, annotation fade-in, and floating button dissolve and quick-action spring.
- **Tactile feedback (`LSPlusHaptics`)**: cached and prepared impact, selection, and notification generators with cooldown debouncing, so touch-down and commit never double-buzz.
- **Performance and smoothness**: removed 20 Hz joystick notification and full-table reload storms, quick-menu rebuild flicker, and uncached cell creation. Targeted visible-row updates, cached SF Symbols, cell styles, section headers, header layout, and shadow paths. Debounced camera recentering while typing coordinates, a 1 Hz route countdown, a generation guard on search completions, and native scroll-versus-touch arbitration.
- **Fixes**: removed the white block that could appear across the middle of the tucked floating button; removed the stale "Set Start and Destination…" footer and fixed route mode leaking into the Saved tab; fixed the GPS Drift toggle row mismatch crash; fixed bottom-row clipping and Light/Dark appearance switching.

## Build

```bash
export THEOS=/path/to/theos
make clean
make
```

macOS CI compiles with `xcrun --sdk iphoneos clang -target arm64-apple-ios14.0`, links with `-Wl,-segalign,0x4000`, and ad-hoc signs with `codesign -s - -f`.
