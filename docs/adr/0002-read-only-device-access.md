# 0002. Keep access to the recorder read-only

- **Status:** Accepted
- **Date:** 2026-12-15
- **Change:** [`PLB-001`](../../spdd/prompt/PLB-001-202612151755-%5BFeat%5D-bluetooth-download.md)

## Context

The recorder's Bluetooth protocol is undocumented by its maker. The same channel that downloads audio also deletes recordings, changes settings and binds the device. A wrong command could lose a recording that exists nowhere else.

## Decision

- Send only the signature (0xFE10), handshake (1), list (26), download start (28) and download stop (29).
- Expose no public way to send an arbitrary command, and lock the list with a test.
- Write our own implementation from the protocol description in plaude-archiver (MIT), instead of running that project's app.

## Consequences

- A recording stays on the recorder after a download; freeing space is done in the Plaud app.
- A new command requires a new ADR and a change to the constitution.

## Alternatives considered

- **Use the plaude-archiver app:** it sets the clock on every connection and can delete recordings.
- **Delete after a verified download:** convenient, but one bug would lose audio for good.
