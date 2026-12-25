# plaud-bridge constitution

The non-negotiable rules of this repository. They hold for every change, by any person or agent, and win over any canvas or ADR that says otherwise. Changing a rule takes an ADR accepted by Rafael and an update to this file in the same commit.

## Rules

1. **Language.** Answer in pt-BR. Code, documents and commits in English; `spdd/`, `AGENTS.md` and `CLAUDE.md` in pt-BR.
2. **Process.** A change in behavior goes through SPDD: it gets an analysis and a REASONS Canvas in `spdd/`, and the agent goes on without a stop up to a result Rafael can see: the pull request, with the report of the work. The deep validation comes after his ok on that result, in the same pull request. The canvas is fixed before the code when reality disagrees.
3. **The recorder is read-only.** The code has no command that deletes recordings, changes settings, sets the clock, controls recording, updates firmware, or binds or unbinds the device.
4. **Only Rafael's own recorder.** The bridge connects only to a recorder already bound to the account that signed in.
5. **Credentials stay in the Keychain.** No token, signature, key, serial number or user id in the repository, in a log or in a plain file.
6. **Recordings stay on the Mac.** No audio and no transcript leaves the machine through this project. No recording enters the repository.
7. **Network.** The only remote host the project contacts is Plaud's own, only to obtain the device identity, and never to upload. On this Mac it may also contact OpenWhispr, only on 127.0.0.1.
8. **Code.** Zero comments, zero warnings, Swift Testing for all protocol and crypto logic.
9. **Verification.** Protocol code is tested with fixtures before it talks to the recorder. Never claim to have verified what was not verified on the real device.
10. **Human approval.** Every merge into `development` or `main` waits for Rafael's ok, asked each time, the phase pull request included. Each of these needs its own ok too: a push to either branch, a tag, a release and a change of the repository's visibility.

## Where things are

| What | Where |
| --- | --- |
| Analyses, canvases and reviews | [spdd/](../spdd/README.md) |
| Decisions and why | [adr/](adr/README.md) |
| What is missing and what comes next | [backlog.md](backlog.md), [roadmap.md](roadmap.md) |
