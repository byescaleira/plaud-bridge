# Changelog

The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and versions follow [Semantic Versioning](https://semver.org/).

## [Unreleased]

### Added

- Project structure: constitution, roadmap, decisions and the SPDD index.
- PolyForm Noncommercial 1.0.0 license.
- `scan`, `identity --synced`, `list` and `download` commands for a Plaud Note Pro over Bluetooth.
- `watch` command, which waits for the recorder, keeps the connection open and saves each new recording. It waits when Bluetooth is off.
- Notes in OpenWhispr: `watch` hands over each new recording, and `deliver` hands over the ones already saved.
