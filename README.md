# LSpoof+

<p align="center">
  <img src="docs/assets/icon.png" width="96" height="96" alt="LSpoof+ Icon" style="border-radius: 22px;">
</p>

<h3 align="center">Tweak iOS Location Spoofer</h3>

<p align="center">
  GPS location spoofer for sideloaded iOS apps. Supports Life360. <strong>Dylib Tweak File</strong><br>
  <sub>SHA256: <code>d506ee12b19a14c66b76b00b7eefe195dbdd355c464be4ac429622ae283dc61b</code> &bull; <a href="https://www.virustotal.com/gui/file-analysis/Y2VkOWZkZWI5NTgzNWRhMTBlOWQ3MTM3YjEyOGY3NWM6MTc5ODMzMTY5Mg==">VirusTotal</a></sub>
</p>

<p align="center">
  <a href="https://getsentrix.github.io/LSpoof-Plus/"><img src="https://img.shields.io/badge/Website-Showcase-09090b?style=flat-square&logo=apple" alt="Showcase Website"></a>
  <a href="https://github.com/getsentrix/LSpoof-Plus/releases/latest"><img src="https://img.shields.io/github/v/release/getsentrix/LSpoof-Plus?style=flat-square&color=09090b" alt="Latest Release"></a>
  <a href="https://github.com/getsentrix/LSpoof-Plus/blob/main/LICENSE"><img src="https://img.shields.io/github/license/getsentrix/LSpoof-Plus?style=flat-square&color=09090b" alt="License"></a>
</p>

<p align="center">
  <img src="showcase.gif" width="540" alt="LSpoof+ Showcase Video Preview" style="border-radius: 14px; box-shadow: 0 8px 30px rgba(0,0,0,0.5);">
</p>

---

## What it does

- Changes the GPS location that one sideloaded app sees, without changing your iPhone's real location.
- Lets you pick a spot on a map, type exact coordinates, save favorites, or follow a route on foot, by bike, or by car.
- Adds small natural GPS movement so a held spot does not look frozen.
- Runs inside the app you inject it into. Apple Maps, Find My, and other unmodified apps keep using your real GPS.
- Works on iOS 14.0 and newer, including newer iPhones (16 KB segment alignment, ad-hoc signed arm64 dylib).

## Before you start

- You need a **decrypted** copy of the target app (LiveContainer, TrollStore, or Sideloadly can load the dylib into it).
- You need `LocationSpoofer.dylib` from the [latest release](https://github.com/getsentrix/LSpoof-Plus/releases/latest).
- Check the SHA256 in `SHA256SUMS` after downloading so you know the file is the real one.
- LSpoof+ only works in the app you inject it into. It does not change system location services.
- Nothing happens until you turn on **Spoofing** in the Location tab, or tap **Start Route** in the Route tab.

---

## How to install

### LiveContainer (recommended)

1. Download `LocationSpoofer.dylib` from [Releases](https://github.com/getsentrix/LSpoof-Plus/releases/latest).
2. Open **LiveContainer** and go to the **Tweaks** page.
3. Create a new folder for the tweak and move `LocationSpoofer.dylib` into that folder.
4. Open the decrypted app's settings inside LiveContainer and set its tweak folder to the folder you just made.
5. Launch the app. The floating LSpoof+ button should appear on screen.
6. If the button does not appear, close the app completely and open it again. Some host apps need one clean relaunch after adding a tweak.

### Sideloadly

1. Download `LocationSpoofer.dylib` from [Releases](https://github.com/getsentrix/LSpoof-Plus/releases/latest).
2. Drag your decrypted `.ipa` into Sideloadly.
3. Open **Advanced Options**.
4. Under **Inject Dylibs / Frameworks**, add `LocationSpoofer.dylib`.
5. Click **Start** and wait for the install to finish.
6. Open the sideloaded app and look for the floating LSpoof+ button.

### TrollStore / Azule

```bash
azule -i App.ipa -o SpoofedApp.ipa -f LocationSpoofer.dylib
```

1. Run the command with your decrypted `.ipa` and `LocationSpoofer.dylib` in the same folder.
2. Install `SpoofedApp.ipa` with TrollStore.
3. Open the app and look for the floating LSpoof+ button.

<details>
<summary>Install checks if the menu will not open</summary>

- Make sure the app is decrypted. A dylib cannot be injected into an App Store app directly.
- Make sure the tweak folder in LiveContainer points to the folder that actually holds the `.dylib`.
- Check that `LocationSpoofer.dylib` is not inside a nested folder by mistake.
- Force close the host app and launch it again.
- If the button is hidden, turn **Floating Button** back on in the Location tab, or use the 3-finger hold below.
- Launch crash? The tweak skips its optional hooks for one launch after a crash and writes details to `LSpoofPlus-crash.log` in the app's support folder.

</details>

---

## How to open the menu

Pick whichever way is easiest at the moment:

1. **Tap the floating status button** (default on). It shows the current state: off, holding a location, moving on a route, or paused.
2. **Hold three fingers anywhere on the screen for 0.8 seconds.** This works even if you turned the floating button off.
3. **Hold the floating button** for quick actions without opening the full menu.

The menu opens as an iOS sheet with three tabs: **Location**, **Route**, and **Saved**. Pull the sheet down to close it. The floating button fades out while the sheet is open and comes back when you close it.

### Floating button controls

- **Tap**: open the menu.
- **Hold**: quick actions. While a route is running you get Slower, Pause / Resume, Faster, and Stop and Hold Here. Otherwise you get Resume Saved Route (if a checkpoint exists) and Apply Last Location (if you have recent spots). You also get Joystick, Start / Stop Recording, Open LSpoof+, Tuck into Edge, and Turn Off.
- **Drag**: move it anywhere on the screen. Throw it left or right to tuck it into the screen edge. Tap a tucked bar to bring it back.
- **Progress ring**: shows route progress while a route is running.
- **Waiting text**: shows the reason and countdown when a route is waiting at a stop or light.
- **Red dot**: shows while real-location recording is active.
- **VoiceOver**: the button exposes its state and all quick actions to VoiceOver.

You can turn the button off in **Location → Preferences → Floating Button** and still open the menu with the 3-finger hold.

---

## The three tabs

| Tab | What lives there |
| --- | --- |
| **Location** | Master Spoofing switch, map and coordinates, heading, GPS drift, preferences, safe zone, schedules, joystick, Save Settings |
| **Route** | Start, Destination, Stops, directions, route playback, speed and motion, drawing, real roads, import/export, recording |
| **Saved** | Bookmarks, Saved Routes, Recent Locations, Backup and restore |

<details>
<summary><strong>Location tab</strong> — click to expand</summary>

- **Status**: the main **Spoofing** switch. This is the single switch for every location change in the tweak. If it is off, routes, joystick, quick actions, and schedules do nothing.
- **Selected Location**: the map and status pill. Tap or drag the map to move the pin, long-press for more options, and tap the status pill to stop spoofing.
- **Coordinates**: Latitude, Longitude, and Altitude fields with a `+/-` sign toggle. Typing coordinates updates the pin; the map recenters after you pause typing.
- **Bearing & Direction**: compass heading slider from 0° to 359°. Apps that ask for heading get the spoofed value.
- **GPS Drift**: radius from 5 m to 150 m with a dashed circle on the map, plus a Drift Pattern: **Still (exact)**, **Natural drift**, **Orbit**, or **Patrol**.
- **Preferences**: Units (Automatic, Metric, Imperial), Floating Button on/off, Keep Last Location, Show Real Location, and Appearance (Light or Dark).
- **Safety → Disable Spoofing Near Safe Zone**: pick your real GPS or any saved bookmark as the safe zone, set the radius, and choose whether background return is allowed. When your phone's real GPS enters that circle, spoofing turns off.
- **Actions**: Schedule Location, Move by Hand / Joystick, Save Settings, and Stop Spoofing.

**Save Settings** commits the coordinate, heading, drift, preferences, and safety options at once, then closes the sheet.

</details>

<details>
<summary><strong>Route tab</strong> — click to expand</summary>

- **Start and Destination**: tap either row to search, or tap the map when that waypoint is selected. A reticle button snaps Start to your current GPS or spoofed location.
- **Stops**: tap **Add Stop**, then tap the map to place a numbered stop. Up to 10 stops. Drag the pin or use the search button on the row. Tap a stop to expand inline settings:
  - **Next Leg Path**: Walking, Driving, or Direct.
  - **Wait Here**: Off, 30s, 1m, 3m.
  - **Place Type**: None, Gate, Parking Garage (with 1–10 floor stepper and clockwise / counterclockwise spiral), or Drive-Thru.
  - Swipe a stop row to delete it.
- **Clear Route**: resets start, destination, stops, drawn legs, road data, directions, and checkpoints without turning off spoofing.
- **Get Route Directions**: computes Apple Maps directions for each leg. Directions never start automatically; you tap this button when you are ready.
- **Start Route**: appears once directions (or an imported / drawn route) are ready. Tapping it enables spoofing and starts moving. No route starts on its own.
- **Route Controls** (while running): live speed, time left, Pause / Resume, Stop, Slower, Faster, and Hold Here. The countdown updates once a second.
- **Transport & Speed**: Walk, Jog, Run, Bike, Drive, or Custom speed field.
- **Motion & Speed**: Smooth Motion, Motion Style (Gentle / Normal / Sporty), Speed Variation, Synthetic Traffic Lights, Default Stop Wait, and **Finish In…** (including Match Apple Maps Traffic and Replay at Recorded Pace).
- **Route Tools**:
  - **Draw Direct Path**: one-finger freehand paint on the map, two-finger drag to pan, Undo / Done toolbar, and optional road snapping (locks onto roads within 25 m, holds to 45 m, then paints freely).
  - **Look Up Real Roads**: optional OpenStreetMap lookup for posted speed limits, traffic lights, stop signs, gates, and tunnels. Adds **Follow Speed Limits**, **Stops at Lights & Signs**, and **Signal Loss in Tunnels** toggles.
  - **Save Route**, **Schedule Route**, **Import Track or Map Link** (GPX, TCX, FIT, Apple / Google / Waze links, decimal or DMS coordinates), **Export or Share Route**.
  - **Record Real Route**: records your phone's real path, lets you name and save it, and loads it ready to replay at the recorded pace.
  - **Keep Moving in Background** and **Resume Saved Route** from a checkpoint after a relaunch.

Routes save a checkpoint every 5 seconds while running. If the app restarts, **Resume Saved Route** picks up from that spot.

</details>

<details>
<summary><strong>Saved tab</strong> — click to expand</summary>

- **Saved Bookmarks**: save the current pin with a name, filter by name, edit, reorder, or swipe to apply / delete. Each bookmark can have its own GPS drift radius.
- **Saved Routes**: tap to open a saved route in the Route tab.
- **Recent Locations**: your last 5 spots, with place names resolved in the background. Tap to apply right away.
- **Backup**: export everything to a file, or copy / restore a JSON backup from the clipboard.

</details>

---

## Good to know

> - **Nothing is spoofed until you turn it on.** With no saved location, LSpoof+ stays off or falls back to your real GPS. There is no hardcoded default city.
> - **Start Route turns spoofing on by itself.** Every other location change needs the Location tab's Spoofing switch to be on.
> - **Held locations look still.** Speed is reported as 0 and course is invalid, so apps do not show "Driving" while you are standing still.
> - **Safe zone can turn spoofing off.** If your real GPS reaches the safe zone circle, spoofing stops automatically.
> - **Only the injected app is affected.** Your system GPS stays real.
> - **Crash protection.** Optional hooks run inside guards and disable themselves if they fail, so a bad hook does not take down the host app. Logs go to `LSpoofPlus-crash.log`.

## Troubleshooting

- **Menu will not open**: use the 3-finger hold (0.8 s). If that also fails, check the install steps above and relaunch the app.
- **Location does not change**: turn on the Spoofing switch in the Location tab and tap **Save Settings** (or start a route).
- **App shows an old spot**: force close the host app and open it again. Life360 and similar apps may also need a moment to pick up the next location update.
- **Joystick does not move**: turn Spoofing on first. The joystick shows "Spoofing off · enable in Location to move" until the switch is on.
- **Wrong units**: change **Location → Preferences → Units**. Safe zone radius and speed fields follow that choice.
- **Backup will not restore**: copy the full JSON text, or use a `.json` backup file exported by LSpoof+.

Full list of changes: [CHANGELOG.md](CHANGELOG.md) · [All releases](https://github.com/getsentrix/LSpoof-Plus/releases)

---

## Build from source

```bash
export THEOS=/path/to/theos
make clean
make
```

Output: `.theos/obj/debug/LocationSpoofer.dylib` (arm64 iOS 14.0+, 16 KB segment alignment, ad-hoc signed).

## License

MIT License. Maintained by [getsentrix](https://github.com/getsentrix).
