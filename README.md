<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/readme/header-dark.svg">
  <img src="docs/readme/header-light.svg" alt="plaud-bridge" width="100%">
</picture>

![Status](https://img.shields.io/badge/status-under%20construction-a9a8a3?labelColor=232227)
![Platform](https://img.shields.io/badge/platform-macOS-a9a8a3?labelColor=232227)
![License](https://img.shields.io/badge/license-PolyForm%20Noncommercial-62626a?labelColor=232227)

**plaud-bridge will bring recordings from a Plaud Note Pro to the Mac over Bluetooth and hand them to OpenWhispr, which transcribes them locally.** It is for Rafael's own recorder.

## What it is for

The recorder normally sends its audio through the Plaud app and Plaud's cloud. This project aims for a direct path: recorder, Mac, local transcription. Plaud's service is still needed once, to obtain the identity the recorder asks for.

## Status

Under construction. The code is on the [`feature/bluetooth-download`](https://github.com/byescaleira/plaud-bridge/tree/feature/bluetooth-download) branch and has not been tried on a real recorder yet.

| | |
| --- | --- |
| Owner | Rafael Escaleira |
| Runs on | macOS |
| Recorder | Plaud Note Pro |

## Documents

- [Roadmap](docs/roadmap.md): the phases
- [Constitution](docs/constitution.md): the rules that always hold
- [All documents](docs/README.md)

## License

[PolyForm Noncommercial 1.0.0](LICENSE.md). The source is open to read, use, change and share for noncommercial purposes. Commercial use needs permission.

Not affiliated with Plaud or OpenWhispr. "Plaud" is a trademark of its owner.

---

<sub>Part of <a href="https://byescaleira.com">byescaleira</a></sub>
