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
| Sync everything in the Plaud app | Every recording in the app | Rafael confirmed on 2026-12-15 |
| `identity --synced` | "Identity saved." | Passed on 2026-12-15 |
| Open the Plaud app | Still connects to the recorder | Passed on 2026-12-15: Rafael reports that it still connects |
| Close the app, then `list` | Newest first, with date and size | The encrypted session opened and the recorder answered with an empty list. The session secret opened with the key Plaud returned, so the recorder already held the matching public key: the request returned the existing pair. To repeat with a recording on the device |
| `download` of a 10-second recording | `.ogg` plays with the expected duration | Not run |
| `list` again | The recording is still on the recorder | Not run |
| `download` of a long recording | Completes; note the speed | Not run |

## First download (2026-12-15)

Done with a temporary build, outside the repository, that uses this code but connects once, keeps the connection open and repeats the list. The `download` command itself has not passed this test yet.

| Check | Result |
| --- | --- |
| List with the connection open | Empty until the recording stopped, then one recording of 77,824 bytes |
| Download | 100% in about 2 s, at 58 kB per second |
| File | Opus, mono. `afinfo` reads 18.0 s and `ffmpeg` decodes it without errors, with sound (mean -15.5 dB). Rafael listened to it and confirmed that it is his voice |
| List after the download | The recording is still on the recorder |
| Duration shown by our code | 18.36 s, wrong: Plaud adds a second stream to the file and we counted its time. Fixed, with a test |

## `watch` on the recorder (2026-12-15)

Run with `scripts/run.sh watch`, at commit 12131b4.

| Check | Result |
| --- | --- |
| Waits, then connects by itself | Connected at 19:44:39, after Rafael closed the Plaud apps on the iPhone and on the Mac |
| A new recording with the connection open | Started at 19:44:58, 17.3 s long, saved at 19:45:34 without any action. `afinfo` reads 17.28 s and `ffmpeg` decodes it without errors |
| A recording already in `~/Music/Plaud` | Left alone |
| A recording longer than 2 minutes | Passed, with the phase 2 build at commit 1529fd3: 373.7 s, 1,594,880 bytes, received at 67 kB per second. `ffmpeg` decodes the whole file without errors |
| Battery use with the connection open | Not measured |

## What we learned about the connection (2026-12-15)

The Note Pro shows up in Bluetooth as two devices with different identifiers. One sends the full announcement, with the serial and the protocol, and is the recorder. The other sends only the name, all the time, and is probably the Find My beacon.

- The full announcement was seen only for short periods, from a few seconds to about 95 seconds, after Rafael closed the Plaud app on the iPhone and after our own program disconnected. The cause was found during phase 2: the Plaud app on the iPhone holds the recorder in the background (see the PLB-002 record).
- A build that accepted the name-only device connected to it and got no answer to the account signature. That was the wrong device, so the change was undone.
- While Rafael was recording, one list request got no answer within 15 s.
