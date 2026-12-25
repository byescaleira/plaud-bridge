# 0009. Rafael sees the result before the deep validation, and decides every merge

- **Status:** Accepted
- **Date:** 2026-12-25
- **Change:** none

## Context

Rule 2 of the [constitution](../constitution.md) stopped every change in behavior at the canvas: no code before Rafael's ok on a plan. The result, which is what he can judge, came last. Rule 10 asked for his ok on a push to `development` and did not name the merge of the phase pull request.

The `byescaleira-workspace` plugin changed this cycle in version 0.9.0. Its `sdd` skill keeps the old stop in force in each project until the project changes its own constitution.

## Decision

1. **No stop at the canvas.** A behavior change still gets an analysis and a REASONS Canvas in `spdd/`, with each decision and its reason. The agent goes on without a stop, up to a result Rafael can see.
2. **The result is the phase pull request.** It opens when there is something to see. Its text is the report of the work: what was asked, what was delivered, the decisions and what was not verified yet. This repository is public, so the text carries only what can be public.
3. **The deep validation comes after his ok on that result,** once, in the same pull request: the whole suite, the reviewers and the evidence. Rule 9 does not change: protocol code is still tested with fixtures before it talks to the recorder.
4. **Every merge waits for his ok,** asked each time, the phase pull request included. The agent opens the pull request and does not merge it alone. A push to `development` or `main` needs its own ok too.

An ADR born with a canvas becomes Accepted with the ok on the result, no longer with the ok on the canvas.

## Consequences

- Rafael is asked twice in a change: about the result and about the merge.
- A wrong direction shows up later, with the code already written. Redoing a branch costs less than waiting at every plan.
- An open pull request is not a validated one: its text says what was not verified yet.
- Rules 2 and 10 of the constitution, `AGENTS.md` and the [guide of this folder](README.md) change in the same commit.

## Alternatives considered

- **Keep the stop at the canvas:** Rafael would go on deciding about something not visible yet.
- **Change only the stop at the canvas:** the constitution would still not say who decides the merge into `development`.
