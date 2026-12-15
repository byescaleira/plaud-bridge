# PLB-003: QA

Never write the text of a note, a serial number, a certificate name or a token in this file.

## Without the recorder (2026-12-15)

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
| Install with the certificate | Icon in the menu bar, requests from macOS once | Not run yet |
| Menu on a light and a dark menu bar, and with VoiceOver | Readable, and the state is spoken | Not run yet |
| Recording longer than 5 minutes | The Mac does not end the connection; one note | Not run yet |
| Release, use the Plaud app, reconnect | The Plaud app connects; the Mac comes back | Not run yet |
| Close and open the lid | Comes back by itself | Not run yet |
| Restart the Mac | The app opens by itself | Not run yet |
| Install again | macOS asks for nothing | Not run yet |
| Waiting while connected, for 10 minutes | Less than 1% of the processor and 150 MB | Not run yet |
| Recorder's battery over one day | Measured | Not run yet |
