# 0001. Record decisions as ADRs

- **Status:** Accepted
- **Date:** 2026-12-15
- **Change:** none

## Context

plaud-bridge follows the byescaleira workspace process. Each change has its analysis and REASONS Canvas in `spdd/`; a decision that holds beyond one change needs a stable place and a status.

## Decision

- Record each decision about architecture, data, dependencies, device access or credentials in `docs/adr/NNNN-<title>.md`, from [0000-template.md](0000-template.md), and add the line to the [index](README.md).
- One ADR per decision, short, in English.
- Never rewrite an accepted ADR: a new one replaces it, and the old one gets the status **Superseded by NNNN**.

## Consequences

- Each decision has a link that analyses, canvases, commits and reviews can cite.
- A change with a lasting decision includes its ADR in the same commit.

## Alternatives considered

- **Decisions only in canvases or commit messages:** they stay tied to one change and have no status.
