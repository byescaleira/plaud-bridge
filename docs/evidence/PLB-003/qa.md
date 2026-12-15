# PLB-003: QA

Never write the text of a note, a serial number, a certificate name or a token in this file.

## The panel, without the recorder (2026-12-15)

A demonstration copy with the real panel, invented recordings, a silent player and pretend notifications. No Bluetooth, no Keychain, no OpenWhispr.

| Check | Result |
| --- | --- |
| `scripts/test.sh` | 151 tests pass, zero warnings, zero comments |
| Every state, in Portuguese | Pictures of connected, searching, downloading at 63%, released, Bluetooth off, no identity, waiting for OpenWhispr, playing and note ready. All as in the approved drawing. Four of them also in light mode. Transcribing is covered only by tests |
| Menu bar icons | The seven shapes are distinct at 18 points in a picture. Not yet seen on a real menu bar |
| Name of the icon | The title of the state |
| Pointer over the globe | The particles move away |
| Processor, optimized build, panel open | 18 to 21% of one core |
| Processor, panel closed, or the screen locked | 0.01%, and the animation stops |
| Memory, panel open | 62 MB |
| macOS opens the recordings already saved | All five, for playback and for the waveform. Opened without playing |
| `scripts/install.sh` with a swap that fails | The previous app is back. Simulated in a temporary folder |
| `scripts/build.sh` with a certificate required and a local signature asked for | Refuses |
| Keyboard, VoiceOver, Reduce Motion, Increase Contrast | Not run yet |

## The first version, with a menu (2026-12-15)

| Check | Result |
| --- | --- |
| `scripts/test.sh` | 118 tests pass, zero warnings, zero comments. The menu bar tests were repeated 8 times without a failure. Recorder, OpenWhispr and login registration are pretend ones |
| Menu contents | A demonstration app with the real menu and invented states printed its own menu: connected, searching, downloading, Bluetooth off, released, no identity, Bluetooth denied, no recordings and OpenWhispr closed. All as in the canvas, in English; all but "no recordings" also in Portuguese |
| Text VoiceOver receives for the icon | The state of the recorder, not the name of the symbol. Fixed during this check; not heard with VoiceOver |
| Waiting, in the demonstration app, without Bluetooth | No measurable processor time in 30 s, 72 MB of memory |
| Second copy opened while `watch` runs | Leaves without a window |
| `watch` in a second terminal | "plaud-bridge is already running.", exit code 1 |
| `scripts/run.sh` without a command | Usage text, exit code 64 |
| `scripts/install.sh` while `watch` runs | Refuses and changes nothing |
| `scripts/build.sh` with a certificate required and none present | Refuses and explains how to create one |

## With the recorder, with Rafael

| Step | Expected | Result |
| --- | --- | --- |
| Install with the certificate | Icon in the menu bar, requests from macOS once | Installed in `/Applications` with a valid signature and registered to open at login. It connected to the recorder 11 s after it started searching (macOS Bluetooth log). Rafael confirmed that it worked; which requests macOS made was not noted |
| Panel and icon on a light and a dark menu bar, and with VoiceOver | Readable, and the state is spoken | Not run yet |
| Open the panel with a click and close it with Esc | Opens and closes; the animation stops | Confirmed by Rafael on 2026-12-15. With the panel closed, 0% of the processor for one minute |
| Listen to a recording | Sound, position and jump | Rafael confirmed the sound on 2026-12-15. The jump was not confirmed separately |
| Notification of a real note | Silent, and the click opens OpenWhispr | Not run yet |
| Recording longer than 5 minutes | The Mac does not end the connection; one note | Not run yet. Rafael prefers not to record only for the test; to be checked with the next long recording he needs |
| Short recording | One note, without a click | Not run yet |
| Release, use the Plaud app, reconnect | The Plaud app connects; the Mac comes back | Not run yet |
| Close and open the lid | Comes back by itself | Not run yet |
| Restart the Mac | The app opens by itself | Not run yet |
| Install again | macOS asks for nothing | The panel version replaced the first one at 22:42:22 on 2026-12-15 and was connected to the recorder 1 s later (macOS Bluetooth log), so no request held it. Rafael has not said whether any appeared |
| Waiting while connected, panel closed, for 10 minutes | Less than 1% of the processor and 150 MB | Not run yet |
| Recorder's battery over one day | Measured | Not run yet |

## Found during the installation

The first signature failed: this Mac had only the expired copy (2023) of Apple's intermediate certificate. Rafael added the current one, "G3", which comes with Xcode, to the login keychain, and the signature became valid.
