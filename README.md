<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/readme/header-dark.svg">
  <img src="docs/readme/header-light.svg" alt="plaud-bridge" width="100%">
</picture>

![Status](https://img.shields.io/badge/status-under%20construction-a9a8a3?labelColor=232227)
![Platform](https://img.shields.io/badge/platform-macOS-a9a8a3?labelColor=232227)
![License](https://img.shields.io/badge/license-PolyForm%20Noncommercial-62626a?labelColor=232227)

**plaud-bridge downloads recordings from a Plaud Note Pro to the Mac over Bluetooth, decrypts them and saves them as audio files.** It is for people who own the recorder and want the audio on their own machine. It can hand each recording to OpenWhispr, which transcribes it on the same Mac and keeps the text as a note.

## Status

Under construction. `watch` has saved recordings of up to 6 minutes from a real Note Pro and turned them into notes in OpenWhispr. Longer recordings have not been tested on the recorder yet.

| | |
| --- | --- |
| Runs on | macOS 26 or later |
| Built with | Swift 6, no external dependencies |
| Recorder | Plaud Note Pro that announces protocol 20 |

## Features

- **Read-only on the recorder.** There is no command to delete recordings, change settings or update firmware.
- **Notes in OpenWhispr.** Each new recording becomes a note in a "Plaud" folder, transcribed by the local model chosen in OpenWhispr. If OpenWhispr is closed, the recording waits.
- **Audio stays on the Mac.** Plaud's service is contacted only by the `identity` command, to get what the recorder asks for. Signing in may go through Google or Apple, if that is how your account works.
- **Credentials in the Keychain.** The account token is never written to disk.
- **Bluetooth is not private.** The recorder's protocol reuses its session key, so someone nearby capturing the radio may read parts of the exchange. Recordings normally carry their own encryption.
- **Checked files.** A recording is delivered only with the exact size and every audio page intact.

## Getting started

You need Xcode 27, a recorder already paired with your Plaud account, and the Plaud apps closed.

1. Run the tests and build the app: `scripts/test.sh`, then `scripts/build.sh`.
2. Find the recorder: `scripts/run.sh scan`.
3. Sync every recording in the Plaud app, then get the identity: `scripts/run.sh identity --synced`.
4. List and download: `scripts/run.sh list`, then `scripts/run.sh download 1`. Files go to `~/Music/Plaud`.
5. Or leave it waiting: `scripts/run.sh watch`. The Plaud app on the phone must not be connected to the recorder (see below). Record; each recording that is not in `~/Music/Plaud` yet is saved there. Stop it with Control-C to use the Plaud app again. The Mac does not sleep on its own while it runs.
6. For notes, open OpenWhispr and choose a local model under Settings > Speech to Text. `watch` then creates a note for each recording it saves. For recordings that were already in `~/Music/Plaud`, stop `watch` and run `scripts/run.sh deliver`. If the Notes tab shows an introduction instead of your notes, press Get Started.

**If `watch` does not connect, the phone is probably holding the recorder.** The Plaud app stays connected in the background, and a connected recorder is invisible to the Mac. Turn off the Bluetooth permission of the Plaud app in the phone's settings, and turn it on again when you want to use that app.

**OpenWhispr has its own cloud backup.** It is off by default. If you turn it on, OpenWhispr copies these notes to its cloud too. plaud-bridge cannot tell whether it is on.

**Read this before step 3.** It asks Plaud for the key pair of your recorder. Nobody has documented whether Plaud returns the existing pair or creates a new one. A new pair could make older recordings unreadable or force you to pair the Plaud app again. The program asks only once.

## Documents

- [Roadmap](docs/roadmap.md): the phases
- [Constitution](docs/constitution.md): the rules that always hold
- [All documents](docs/README.md)
- [Third-party notices](THIRD_PARTY.md)

## License

[PolyForm Noncommercial 1.0.0](LICENSE.md). The source is open to read, use, change and share for noncommercial purposes. Commercial use needs permission.

Not affiliated with Plaud or OpenWhispr. "Plaud" is a trademark of its owner.

---

<sub>Part of <a href="https://byescaleira.com">byescaleira</a></sub>
