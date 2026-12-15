# PLB-002: QA

Never write the text of a note, the bridge password, a serial number or a token in this file.

## Without the real OpenWhispr (2026-12-15)

| Check | Result |
| --- | --- |
| `scripts/test.sh` | 90 tests pass, zero warnings, zero comments. The delivery tests use a pretend OpenWhispr and invented data |
| Local connection from a signed app | A temporary app with the same signature options reached `/v1/health`, with and without an exception in `Info.plist`, so none was kept |

## With OpenWhispr 1.12.7, with Rafael (2026-12-15)

| Step | Expected | Result |
| --- | --- | --- |
| `deliver` with three saved recordings | Three notes in "Plaud", exit code 0 | Passed. Rafael ran it; three "Note created" lines |
| Title, duration, source file and folder | As in the canvas | Passed, read from OpenWhispr's database without the text. The notes are in the personal space and have no cloud copy |
| The text, in Portuguese | Matches what was said | Passed: Rafael read the notes and confirmed. Recordings of 6.5 to 18 s, one voice |
| `deliver` again | No new note | Passed: "Every recording was already delivered.", still three notes |
| Audio files | Untouched | Still in `~/Music/Plaud`, and `ffmpeg` decodes the three without errors |
| `watch` with OpenWhispr closed, then opened | Waits, then creates the note | Passed. A 13.3 s recording was saved, "OpenWhispr is not open. Recordings will wait." appeared once, and the note was created 12 s after OpenWhispr was opened. Four notes in total, none repeated |
| `watch` with a recording longer than 2 minutes | One note with the whole text | Passed. Recording of 6 min 14 s, saved at 21:15:19; the note was created 54 s later, with 1,342 words, in "Plaud" and without a cloud copy. Rafael checked it and confirmed |

The notes did not show at first: the Notes tab was still on OpenWhispr's own introduction, which hides the list until "Get Started" is pressed.

## Connection seen during this test

- `watch` was started about 10 minutes after the previous run ended and found nothing for more than 3 minutes. Listening for 40 s showed only the name-only announcement.
- It connected after Rafael opened and closed the Plaud app on the iPhone.
- The connection dropped once, and `watch` came back by itself without the iPhone and saved the recording.
- Closing the lid ended `watch` with "Bluetooth is off or unavailable on this Mac." The Mac turns Bluetooth off when it sleeps. `watch` now waits for Bluetooth to come back; confirmed with the real lid: the Mac slept from 20:58:28 to 20:59:38, `watch` said "Bluetooth is off. Waiting for it to come back." once and connected again by itself.
- Cause of the missing announcement: the Plaud app on the iPhone held the recorder in the background. For 90 s, and again for more than 2 minutes, the Mac saw only the name-only announcement. After Rafael turned off Bluetooth in the iPhone's settings, the full announcement appeared, first at intervals and then without a gap for at least 50 s. `watch` then connected in under 24 s, without opening the Plaud app.
- The connection dropped twice before the long recording was saved, and `watch` came back by itself both times. The macOS Bluetooth log shows that the Mac ended both connections, at 21:10:42 and 21:12:54, while the recorder was recording and not answering. That matches our own limit of 2 minutes without an answer, so `watch` does this in every recording longer than that. To be fixed in PLB-003.
- The recorder's Bluetooth identifier on this Mac changed between sessions, so it cannot be used to recognize the recorder.
