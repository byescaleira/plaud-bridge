# 0003. Request the device keys once and keep them in the Keychain

- **Status:** Accepted
- **Date:** 2026-12-15
- **Change:** [`PLB-001`](../../spdd/prompt/PLB-001-202612151755-%5BFeat%5D-bluetooth-download.md)

## Context

The recorder opens a session only for a client that holds a key pair issued by Plaud's service. No source proves whether asking for it returns the existing pair or creates a new one. A new pair could make older encrypted recordings unreadable or force the Plaud app to pair again. Rafael accepted this risk on 2026-12-15, provided every recording is synced first.

## Decision

- Require the explicit `--synced` flag before contacting Plaud.
- Request the serial signature first, to prove that sign-in, region and response parsing work.
- Request the key pair once. Save the raw response to the Keychain before parsing it, and never request it again automatically.
- Keep the identity in the Keychain, on this Mac only. Keep the account token in memory only.

## Consequences

- After the request, the Plaud app's connection to the recorder must be checked and recorded.
- Losing the Keychain item means making the same decision again.

## Alternatives considered

- **Plaud's official CLI:** no key risk, but the audio goes through Plaud's cloud. It stays as the fallback.
- **Store the keys in a file:** simpler, and readable by any process of the user.
