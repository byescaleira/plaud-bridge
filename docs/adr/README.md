# Architecture decisions (ADRs)

Each decision that shapes plaud-bridge beyond a single change gets a short record here: the context, what was decided, the consequences and the alternatives.

## When to write one

- Architecture, targets and the dependencies between them; a new external dependency.
- Data: schema, migration, CloudKit, backup, what leaves the device.
- Platform, minimum version, system integration, monetization.
- Any rule that goes against the [constitution](../constitution.md) or the `byescaleira-sdd` skill (the constitution changes in the same commit).

## How to write one

1. Copy [0000-template.md](0000-template.md) to `NNNN-<titulo-em-kebab-case>.md`, with the next free four-digit number and the title in English.
2. Fill it in in English, short: one decision per ADR.
3. Status: **Proposed** while it waits for the user (born together with the change's canvas, cited in Approach, and the **Change** line points to it); **Accepted** with the ok (the result's, when there is a canvas); **Superseded by NNNN** when another ADR replaces it (the old one is not deleted or rewritten, it only gets the new status).
4. Add the line to the index below, in the same commit.

## Index

| ADR | Title | Status |
| --- | --- | --- |
| [0001](0001-record-architecture-decisions.md) | Record decisions in ADRs | Accepted |
| [0002](0002-read-only-device-access.md) | Keep access to the recorder read-only | Accepted |
| [0003](0003-request-device-keys-once.md) | Request the device keys once and keep them in the Keychain | Accepted |
| [0004](0004-noncommercial-source-available-license.md) | License the project for noncommercial use | Accepted |
| [0005](0005-hand-recordings-to-openwhispr-on-this-mac.md) | Hand recordings to OpenWhispr on this Mac | Accepted |
| [0006](0006-keep-the-recorder-connected-from-the-menu-bar.md) | Keep the recorder connected from a menu bar app | Accepted |
| [0007](0007-sign-with-an-apple-development-certificate.md) | Sign the app with an Apple Development certificate | Accepted |
| [0008](0008-show-the-recorder-in-a-particle-panel.md) | Show the recorder in a particle panel | Accepted |
| [0009](0009-result-first-and-every-merge-with-an-ok.md) | Rafael sees the result before the deep validation, and decides every merge | Accepted |
