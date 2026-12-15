# 0006. Keep the recorder connected from a menu bar app

- **Status:** Accepted
- **Date:** 2026-12-15
- **Change:** [`PLB-003`](../../spdd/prompt/PLB-003-202612152129-%5BFeat%5D-menu-bar.md)

## Context

`watch` already turns each recording into a note, but it needs a terminal window and has to be started by hand. The recorder announces itself only when nothing is connected to it, and the Plaud app on the phone takes it in the background. While the recorder is connected to the Mac, the Plaud app cannot use it.

## Decision

- Run the same program in the menu bar, and register it once to open with the Mac. Turning that off is respected.
- Hold the connection to the recorder until Rafael releases it from the menu. Releasing lasts until Rafael reconnects or the program restarts.
- Keep the connection while Bluetooth reports it as up, even when the recorder does not answer. Start over only after 30 minutes without an answer.
- Show state only through the menu bar icon and the menu. No notifications. Replaced by [ADR 0008](0008-show-the-recorder-in-a-particle-panel.md).

## Consequences

- The Plaud app works with the recorder only after a release.
- The recorder keeps a Bluetooth connection open all day. Its battery use has to be measured.
- The Mac is kept awake only during a download or a transcription, so a recording waits while the Mac sleeps.

## Alternatives considered

- **Connect every few minutes and let go:** kinder to the Plaud app, but the phone would usually win the recorder.
- **Release for a fixed time:** it could take the recorder away in the middle of using the Plaud app.
