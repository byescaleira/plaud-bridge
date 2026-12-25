# Changelog

The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and versions follow [Semantic Versioning](https://semver.org/).

## [Unreleased]

### Added

- Project structure: constitution, roadmap, decisions and the SPDD index.
- PolyForm Noncommercial 1.0.0 license.
- `scan`, `identity --synced`, `list` and `download` commands for a Plaud Note Pro over Bluetooth.
- `watch` command, which waits for the recorder, keeps the connection open and saves each new recording. It waits when Bluetooth is off.
- Notes in OpenWhispr: `watch` hands over each new recording, and `deliver` hands over the ones already saved.
- Menu bar app that opens with the Mac, in English and Brazilian Portuguese: a panel with a globe of particles that shows the recorder's state and the download's progress, the latest recordings, release and reconnect.
- Listening to a recording in the panel, with its waveform.
- Silent macOS notifications when a note is ready or something needs attention.
- `scripts/install.sh`, which installs the app in `/Applications` with an Apple Development certificate.

### Changed

- The connection is kept for up to 30 minutes without an answer, instead of 2, so recordings longer than 2 minutes no longer drop it.
- Each change is shown in its pull request before the deep validation, and every merge waits for an ok ([ADR 0009](docs/adr/0009-result-first-and-every-merge-with-an-ok.md)).
