<p align="center"><img src="icon.png" width="160" alt="Flimmerkiste"></p>

<h1 align="center">Flimmerkiste</h1>

<p align="center">A small Mac app for live TV from your own <b>tvheadend</b> server – with favourites, programme info and 30 minutes of timeshift.</p>

<p align="center">🇩🇪 <a href="README.md">Deutsch</a> · 🇬🇧 <a href="README.en.md">English</a> · 🇫🇷 <a href="README.fr.md">Français</a> · 🇳🇱 <a href="README.nl.md">Nederlands</a> · 🇮🇹 <a href="README.it.md">Italiano</a> · 🇪🇸 <a href="README.es.md">Español</a> · 🇵🇱 <a href="README.pl.md">Polski</a></p>

<p align="center"><img src="screenshot.png" width="720" alt="Flimmerkiste with channel bar, info bar and timeshift"></p>

*Flimmerkiste* is German for “flicker box”, an old nickname for the TV set. The app follows your Mac's language: German, English, French, Dutch, Italian, Spanish or Polish – English for everything else.

## Features

- **Channels from your own server:** The channel list is loaded straight from tvheadend. New channels appear automatically.
- **Favourites:** Up to 6 channels in the top bar, freely chosen and with your own short names (“HD” is dropped automatically). All other channels are under **“More”** on the right.
- **Programme info:** The info bar at the bottom shows the current programme's title, airtime, time left and what's on next. A thin line at the top of the bar shows the progress of the programme.
- **Timeshift:** The app buffers the last 30 minutes of the current channel on your Mac. You can pause, rewind, fast-forward and catch up to live at 1.5× speed.
- **Audio track and subtitles:** Choose original audio, audio description or Dolby and subtitles via the speech bubble icon at the bottom right or the *Sound* menu.
- **Media keys:** The play/pause key, AirPods and Control Center control the app, which also shows channel, programme and logo there.
- **Channel logos** from tvheadend in the bar, the “More” menu and the guide (can be turned off under *View*).
- **No screen saver:** The screen stays on while something is playing. Can be turned off with the cup ☕ at the top right.
- **Picture in picture** (⌥⌘P): The picture floats small and without bars above all windows. Drag to move it, scroll to change the volume, double-click to get the large window back.
- **Reminders and notifications:** Mark a programme in the guide and get a notification two minutes before it starts. Finished recordings are announced too.
- **Volume:** Slider at the bottom right, up to 150 %. The volume is kept when you switch channels or restart the app.
- **Window:** The picture is always 16:9, without black bars. The window can stay on top, and there are three fixed sizes plus full screen.
- **Reliable:** If the connection to tvheadend drops, the app reconnects by itself and keeps the buffer.
- **Guide (EPG):** The programme guide for the next 7 days on every channel, with descriptions. Record single programmes or whole series directly.
- **Recordings:** Search, play and delete finished and scheduled recordings from tvheadend, with pause, seeking and 1.5× speed.
- **Updates:** Once a day the app quietly checks GitHub for a new version and only speaks up if there is one. You can also check manually via *Flimmerkiste → Check for updates …*
- **Picture and sound:** Playback runs on VLCKit, so all common satellite, cable and DVB-T formats work, including MPEG-2 (SD), H.264 (HD) and Dolby audio.

## Download the app

The ready-made app is available as a ZIP under [Releases](https://github.com/pr0xyzer/flimmerkiste/releases/latest) – no Xcode, no building.

1. Download the ZIP, unzip it and drag **Flimmerkiste.app** into your **Applications** folder.
2. The app is not notarised by Apple. So the first time, choose **right-click → Open → Open**, or click **“Open Anyway”** under *System Settings → Privacy & Security*.
3. If macOS says the app is “damaged”, run this once in Terminal:
   `xattr -dr com.apple.quarantine /Applications/Flimmerkiste.app`

Runs on macOS 13 or later, on Apple Silicon and Intel.

## Build it yourself

### Requirements

- macOS 13 (Ventura) or later
- Xcode or the Xcode command line tools: `xcode-select --install`
- a tvheadend server on your network, web port 9981

### Building

Clone the repository (or unzip it) and build it in Terminal:

```bash
git clone https://github.com/pr0xyzer/flimmerkiste.git
cd flimmerkiste
./bauen.sh
```

(`bauen.sh` is German for “build.sh”.) The first time, the script downloads VLCKit, about 85 MB. It is stored in the `Frameworks` folder and reused afterwards. The finished app is installed to `/Applications/Flimmerkiste.app` and opens automatically.

After changing `main.swift`, just run `./bauen.sh` again. Don't delete the `Frameworks` folder, or the script will download VLCKit again.

## First start

1. The app asks for your **tvheadend server**:
   - **Address:** IP or host name, e.g. `192.168.1.20` or `tvserver.local`. Port 9981 is used if none is given.
   - **Username and password:** only needed if tvheadend requires a login. The password is stored in the Keychain.
2. Allow **access to the local network** when macOS asks, otherwise the picture stays black.
3. The server's first four channels become your favourites automatically.

You can change the settings at any time with **⌘,**. With a different server, the favourites are reset.

## Favourites

- **⌘E** or **right-click on the channel bar → Edit favourites …**: Choose a channel or “— empty —” for each of the 6 slots. Optionally enter a short name, e.g. “BBC One” instead of “BBC One HD”. Empty slots are hidden.
- **Reset** brings back the server's first four channels.
- **⌘D** adds the current channel to the end.
- You can remove the current channel from the favourites via the Channels menu or by right-clicking.

## Guide

*Channels → Guide …* (**⌘⇧P**) or a click on the programme title at the bottom opens the guide for the current channel.

- At the top you choose the channel and day (today up to 6 days ahead). The programme on now is shown in bold.
- Below you see the time, length and description of the selected programme.
- **Record** (⌘R) schedules the programme in tvheadend. If it is already scheduled, the button becomes **Delete recording**, and while it is recording, **Stop recording**.
- **Record series** creates a series recording in tvheadend: every episode on this channel is recorded.
- Top right you can **search the whole guide** across all channels and days. Results show date and channel and can be recorded directly.
- **Remind me** sends a notification two minutes before the start; clicking it switches to the channel. The list then shows **🔔 reminder**.
- **Watch** or a double-click switches to the channel.
- In the list, **● scheduled** and **● recording** show what will be recorded.

## Recordings

*Channels → Recordings …* (**⌘⇧A**) opens a list of your recordings. Top left, choose **Finished** (newest first) or **Scheduled** (next first). You can search by title, subtitle or channel. A double-click or **Play** starts the recording in the main window.

- The bottom bar shows **▶︎ RECORDING** in orange, plus channel, date and position, e.g. “12:34 / 45:00”.
- Space, ← / → and ⇧← / ⇧→ work just like with live TV, ⌘J plays at 1.5× speed.
- **⌘L**, a click on “RECORDING” or on a channel at the top takes you back to live TV.
- The first column shows **✓** for watched and the progress in **%** for started recordings. Started ones resume where you left off; *Playback → Play recording from the start* starts over. Right-click to mark as watched or unwatched. The status is also saved in tvheadend, so Kodi sees it too.
- **Delete …** permanently removes a finished recording from the server, cancels a scheduled one or stops a running one. The app always asks first.

## Timeshift

At the bottom left, the info bar shows **● LIVE** in red. When you are behind live, it shows how far, e.g. **⏸ −2:15** (paused), **↺ −2:15** (time-shifted) or **⏩ −2:15** (catching up). Click it to jump back to live. Hover over it to see how many minutes are in the buffer.

- The buffer starts fresh with every channel change, so right after switching you can't go back far yet.
- It lives in a temporary folder and needs up to about 2–3 GB for HD channels. It is deleted when you quit the app.
- When jumping, the picture may break up briefly until the next full frame arrives.

## Languages and translations

All texts live in the `Sprachen` folder (German for “languages”), one file per language (`en.json`, `fr.json` …). The German original is on the left, the translation on the right:

```json
"Aufnehmen": "Record",
```

**All languages except German were translated with AI.** Improvements are very welcome: just edit the file on GitHub and open a pull request, or open an issue. To add a new language, copy `en.json`, name it after the language code (e.g. `sv.json` for Swedish), translate the right-hand side and add the code to `verfuegbareSprachen` in `main.swift`. Missing texts fall back to English.

To try a language without changing your Mac's language:

```bash
defaults write io.github.flimmerkiste AppleLanguages '(fr)'   # undo: defaults delete io.github.flimmerkiste AppleLanguages
```

## Keyboard shortcuts

**Channels**

| Key | Action |
|---|---|
| ⌥⌘1 – ⌥⌘6 | Favourite 1 – 6 |
| ⌘↓ / ⌘↑ | next / previous channel (favourites, then “More”) |
| ⌘⇧P | Guide |
| ⌘⇧A | Recordings |
| ⌘E | Edit favourites |
| ⌘D | Add current channel to favourites |

**Playback**

| Key | Action |
|---|---|
| Space | Pause / resume |
| ← / → | back / forward 10 s |
| ⇧← / ⇧→ | back / forward 1 min |
| ⌘J | catch up (1.5×) |
| ⌘L | back to live |
| ⌘R | reconnect |

**Sound**

| Key | Action |
|---|---|
| ⌥⌘↑ / ⌥⌘↓ | louder / quieter |
| ⌥⌘M | mute / unmute |

**View**

| Key | Action |
|---|---|
| ⌘T | always on top |
| ⌥⌘T | show / hide channel bar |
| ⌥⌘I | show / hide info bar |
| ⌥⌘P | picture in picture |
| ⌘1 / ⌘2 / ⌘3 | window size small (480 px) / medium (800 px) / large (1280 px) |
| ⌃⌘F | full screen |
| ⌘, | server settings |

## Troubleshooting

- **Picture stays black:** Flimmerkiste must be allowed under *System Settings → Privacy & Security → Local Network*. Also check the server address with **⌘,**.
- **“No channels found”:** Address, port or login are wrong. To test, open `http://SERVER:9981/playlist/channels.m3u` in your browser; it should show a channel list.
- **No programme info at the bottom:** The tvheadend user isn't allowed to read the EPG. In tvheadend, allow web interface/EPG access under *Configuration → Users → Access Entries*.
- **Keychain prompt after building:** This is normal, because the app is signed anew with every build. Just choose “Always Allow”.
- **No recordings shown or recording doesn't work:** The tvheadend user needs recording rights (Video recorder/DVR) in the *Access Entries*.
- **Thin bars in full screen:** Many Mac screens are 16:10 instead of 16:9.
- **Old icon in the Dock:** Remove the old app from the Dock and drag Flimmerkiste in again from Applications.

## Files

| File | Contents |
|---|---|
| `main.swift` | the whole app |
| `README.*.md` | this page in German and English (full) and in French, Dutch, Italian, Spanish and Polish (short) |
| `bauen.sh` | build script (downloads VLCKit, compiles, creates the icon, installs the app) |
| `Info.plist` | app name, version, network permissions |
| `Sprachen/` | the app's translations, one JSON file per language |
| `*.lproj` | texts for macOS itself per language (permission prompt, system menus) |
| `bruecke.h` | bridge between Swift and VLCKit |
| `CHANGELOG.md` | changes per version (German) |
| `icon.png` | app icon (1024 × 1024) |
| `screenshot.png` | screenshot for this page |
| `.gitignore` | keeps `Frameworks/` and the built app out of the repository |
| `LICENSE` | licence (CC BY-NC 4.0: attribution, non-commercial) |

## About

Version, server connection and number of channels are shown under **Flimmerkiste → About Flimmerkiste**.

## Support

Flimmerkiste is free. If you like it, I'd be happy about a coffee via [PayPal](https://paypal.me/svenschaefer1979) – also under **Flimmerkiste → Support Flimmerkiste …**.

## Licences

- **Flimmerkiste** © 2026 Mara ([mail@mara-schaefer.com](mailto:mail@mara-schaefer.com)) is licensed under [CC BY-NC 4.0](https://creativecommons.org/licenses/by-nc/4.0/) (see `LICENSE`). You may copy, modify and share the code as long as you credit Mara as the author and don't use it commercially.
- Playback with [VLCKit](https://code.videolan.org/videolan/VLCKit) (LGPL 2.1). VLCKit is not included in the repository; `bauen.sh` downloads it directly from VideoLAN.
- Channels and EPG come from [tvheadend](https://tvheadend.org).
