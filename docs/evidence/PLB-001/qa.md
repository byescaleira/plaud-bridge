# PLB-001: QA

Never write a serial number, user id, token or key in this file.

## Without the recorder (2026-12-15)

| Check | Result |
| --- | --- |
| `scripts/test.sh` | 50 tests pass, zero warnings, zero comments |
| `scripts/build.sh` | Builds without warnings; signed locally (ad-hoc, hardened runtime) |
| `scripts/run.sh identity` | Prints the documented sentence and exits with 4; nothing was requested from Plaud |
| `scripts/run.sh list` without an identity | Prints "No identity saved. Run identity --synced first." and exits with 1 |
| Stopping `scripts/run.sh` with SIGTERM, with a stand-in app | Exits at once and stops only its own app |
| 100 MB recording, made-up data, release build | 106 MB decrypted and checked in 0.56 s; memory grew by 2 MB over the test process baseline, which already held the generated fixture. The whole app was not measured |

## On the recorder, with Rafael

| Step | Expected | Result |
| --- | --- | --- |
| `scan` | Model 883, firmware 1.0.4, protocol 20 | Passed on 2026-12-15. The first try read protocol 5188: one byte between the serial and the protocol was missing from our layout. Fixed and repeated |
| Sync everything in the Plaud app | Every recording in the app | Not run |
| `identity --synced` | "Identity saved." | Not run |
| Open the Plaud app | Still connects to the recorder | Not run |
| Close the app, then `list` | Newest first, with date and size | Not run |
| `download` of a 10-second recording | `.ogg` plays with the expected duration | Not run |
| `list` again | The recording is still on the recorder | Not run |
| `download` of a long recording | Completes; note the speed | Not run |
