# 0007. Sign the app with an Apple Development certificate

- **Status:** Accepted
- **Date:** 2026-12-15
- **Change:** [`PLB-003`](../../spdd/prompt/PLB-003-202612152129-%5BFeat%5D-menu-bar.md)

## Context

The app has a local (ad-hoc) signature, whose identity changes with every build. macOS can then treat each version as a different program and ask again for the Keychain and Bluetooth. Opening an app with the Mac is also not proven with this kind of signature.

## Decision

- Sign the installed app with an Apple Development certificate that Rafael creates in Xcode.
- Keep the local signature for building and testing on a Mac without a certificate.
- Keep the certificate's name, team and number out of the repository.

## Consequences

- macOS should ask for the Keychain and Bluetooth once more, when the signature changes, and not again for later versions. This is checked on the real Mac.
- The certificate expires and has to be renewed in Xcode.
- The app is for this Mac only. Giving it to other people would need another kind of certificate.

## Alternatives considered

- **Keep the local signature:** nothing to set up, but the requests can come back with each version.
- **A self-made certificate:** no Apple account, but it has to be trusted by hand in the Keychain, and no source confirmed that it solves the repeated requests.
