# 0005. Hand recordings to OpenWhispr on this Mac

- **Status:** Accepted
- **Date:** 2026-12-15
- **Change:** [PLB-002](../../spdd/prompt/PLB-002-202612152001-[Feat]-openwhispr-handoff.md)

## Context

Phase 2 turns each downloaded recording into a note in OpenWhispr, which transcribes with a model on the Mac. While it is open, OpenWhispr answers requests on 127.0.0.1 and leaves the port and a password in `~/.openwhispr/cli-bridge.json`, readable only by its owner. Rule 7 of the constitution names Plaud's host as the only one the project contacts, with no exception for the Mac itself. Rule 6 says that no transcript leaves the machine through this project.

OpenWhispr has an optional cloud backup for notes. It is off by default, and the bridge does not tell whether it is on.

## Decision

- The project may contact OpenWhispr on 127.0.0.1, and only there. Rule 7 becomes: "The only remote host the project contacts is Plaud's own, only to obtain the device identity, and never to upload. On this Mac it may also contact OpenWhispr, only on 127.0.0.1."
- Only the local transcription, folder and note requests are used. No request goes to OpenWhispr's cloud.
- The password is read when needed, kept in memory and sent only to 127.0.0.1.
- Notes go only to a folder in the personal space, because OpenWhispr always copies team spaces to its cloud.
- Cloud backup stays Rafael's choice inside OpenWhispr. The README says that turning it on copies these notes too.

## Consequences

- A recording becomes a note without any step by Rafael, and the audio stays where it is.
- The transcription request is not in the documentation that ships with OpenWhispr 1.12.7, so an update may change it. The project checks the version of the bridge and stops the delivery, never the download.
- The project proves itself to OpenWhispr, but cannot check who answers on the port. If OpenWhispr crashes and leaves its file behind, another program on this Mac could take the port, see the path of a recording and pretend that a note was created. The audio itself is never sent, and it stays in `~/Music/Plaud`.
- Rule 6 covers what this project does, not what OpenWhispr does with a note afterwards.

## Alternatives considered

- **OpenWhispr's command-line tool:** uses the same bridge, needs Node and adds a cloud mode.
- **Writing to OpenWhispr's database:** may damage it while the app is open.
- **Refusing to deliver unless cloud backup is off:** the bridge does not give that information, and reading the app's private settings would be fragile.
