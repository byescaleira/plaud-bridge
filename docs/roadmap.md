# Roadmap

| Phase | Change | Delivers | State |
| --- | --- | --- | --- |
| 1 | PLB-001 | Download a recording from the Note Pro to the Mac over Bluetooth, decrypted | Short recordings downloaded with `watch`; a recording longer than 2 minutes is still to be confirmed |
| 2 | PLB-002 | Hand each new recording to OpenWhispr, which transcribes locally and creates the note | Short recordings become correct notes, also when OpenWhispr is opened later; a long recording is still to be confirmed |
| 3 | — | Run on its own in the menu bar: notice the recorder, fetch what is new | Not started |

Phase 2 starts only after phase 1 downloads a real recording. If phase 1 proves impossible on this recorder, the fallback is Plaud's official CLI, which goes through Plaud's cloud.
