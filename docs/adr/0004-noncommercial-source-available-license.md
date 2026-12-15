# 0004. License the project for noncommercial use

- **Status:** Proposed
- **Date:** 2026-12-15
- **Change:** none, this is a repository decision

## Context

On 2026-12-15 Rafael asked for the repository to become public, with a license that does not allow commercial use. The analysis of PLB-001 had chosen a private repository, so that Plaud's internal interface would not be exposed in his name.

## Decision

- Use the [PolyForm Noncommercial License 1.0.0](../../LICENSE.md), unchanged, with a required notice naming Rafael.
- Describe the project as source-available. The Open Source Definition does not accept a ban on commercial use.
- Change the visibility only with the license already on `main`.

## Consequences

- Anyone may read, use, change and share the code for noncommercial purposes. Commercial use needs Rafael's permission.
- Copies made under this license keep it: a later change of license only affects later versions.
- The protocol description, the canvases and the decisions become public together with the code, and copies may remain after the repository is made private again.

## Alternatives considered

- **MIT or Apache 2.0:** open source, and both allow commercial use.
- **Creative Commons BY-NC:** Creative Commons itself advises against its licenses for software.
- **GPL or AGPL:** open source, and they allow commercial use under their terms.
