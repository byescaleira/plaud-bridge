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
5. For notes, open OpenWhispr and choose a local model under Settings > Speech to Text. If the Notes tab shows an introduction instead of your notes, press Get Started.
6. Create an Apple Development certificate in Xcode, under Settings > Accounts > Manage Certificates. Then run `scripts/install.sh`. It installs the app in `/Applications` and opens it in the menu bar. Run it again to update.

## In the menu bar

The app opens with the Mac, waits for the recorder, saves each new recording in `~/Music/Plaud` and hands it to OpenWhispr. Click the icon to open the panel. It follows the language of the Mac, in English or Brazilian Portuguese.

- **The icon** is a small globe of dots. Its shape shows whether the recorder is connected, being looked for, downloading or released, whether a recording is being transcribed, or whether something needs you.
- **The globe** in the panel changes shape with the same states, fills up as a recording arrives, and stays still when macOS is set to reduce motion.
- **Latest recordings** shows the last five with their waveform and whether each one has a note. Press play to listen, or click the waveform to jump. Control-click to show the file in Finder. One without a note can be tried again.
- **Release recorder** lets the Plaud app use the recorder. Choose Reconnect to bring it back. Restarting the app also reconnects.
- **The settings button** has Open at login, OpenWhispr and Quit.
- **Notifications** tell you, without sound, when a note is ready or something needs you while the panel is closed. They show the day and time of the recording, never its text. macOS asks for permission when the first note is ready.

OpenWhispr cannot be asked to open a note that exists only on this Mac, so the buttons and the notifications open OpenWhispr itself.

macOS asks for the Keychain and Bluetooth the first time. The Mac can sleep while the app waits; it stays awake only during a download or a transcription.

**The signature fails.** If the certificate exists but macOS does not accept it, Apple's intermediate certificate is probably missing. Xcode includes it: `security add-certificates -k ~/Library/Keychains/login.keychain-db /Applications/Xcode.app/Contents/SharedFrameworks/DVTFoundation.framework/Versions/A/Resources/AppleWWDRCA-2030.cer`

The terminal still works while the menu bar app is closed: `scripts/run.sh watch` waits for recordings until Control-C, and `scripts/run.sh deliver` creates notes for recordings that were already saved.

**If the recorder is never found, the phone is probably holding it.** The Plaud app stays connected in the background, and a connected recorder is invisible to the Mac. Turn off the Bluetooth permission of the Plaud app in the phone's settings, and turn it on again when you want to use that app. The Plaud app for Mac can open at login and compete for the recorder too; close it, or turn it off under System Settings > General > Login Items.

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
