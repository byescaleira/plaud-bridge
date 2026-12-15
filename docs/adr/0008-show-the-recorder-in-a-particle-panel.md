# 0008. Show the recorder in a particle panel

- **Status:** Accepted
- **Date:** 2026-12-15
- **Change:** [`PLB-003`](../../spdd/prompt/PLB-003-202612152129-%5BFeat%5D-menu-bar.md)

## Context

[ADR 0006](0006-keep-the-recorder-connected-from-the-menu-bar.md) shows state only through the menu bar icon and a native menu, without notifications. After using it, Rafael asked for a more modern interface, and approved a design where a globe of particles changes shape with the state of the recorder. A native menu cannot animate, play a recording or show a waveform.

## Decision

- Replace the native menu with a panel attached to the menu bar icon. This replaces the last decision of ADR 0006; the others stay.
- Draw the globe with what macOS provides, without an external dependency.
- Run the animation only while the panel is on screen.
- Play recordings in the panel, from the files already on this Mac.
- Announce a new note, or a problem that needs Rafael, with a silent macOS notification.

## Consequences

- Keyboard, VoiceOver, Reduce Motion and Increase Contrast have to be checked by hand, because the panel does not get them from the system as a menu does.
- The open panel uses the processor. The prototype took 14% of one core at 60 frames per second.
- macOS asks for permission to show notifications once.
- A notification opens OpenWhispr, not the note: its links only accept notes synced to its cloud.

## Alternatives considered

- **An improved native menu:** less code and accessible from the start, but no animation, progress or playback.
- **An orb of light:** simpler to draw, but it can only change color and speed, while particles can form text, a waveform or a check mark.
