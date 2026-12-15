# Roadmap

| Phase | Change | Delivers | State |
| --- | --- | --- | --- |
| 1 | PLB-001 | Download a recording from the Note Pro to the Mac over Bluetooth, decrypted | Delivered. Confirmed on the recorder with `watch`, with recordings of up to 6 minutes |
| 2 | PLB-002 | Hand each new recording to OpenWhispr, which transcribes locally and creates the note | Delivered. Confirmed with recordings of up to 6 minutes, also when OpenWhispr is opened later |
| 3 | PLB-003 | Run on its own in the menu bar: notice the recorder, fetch what is new, show it in a panel, play recordings and announce notes | In progress |

Phase 2 starts only after phase 1 downloads a real recording. If phase 1 proves impossible on this recorder, the fallback is Plaud's official CLI, which goes through Plaud's cloud.
