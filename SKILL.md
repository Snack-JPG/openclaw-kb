---
name: openclaw-kb
description: Use this skill when an OpenClaw agent needs to capture, approve, retrieve, lint, index, review, or resolve conflicts in the markdown-based organisational Knowledge Base defined by the OpenClaw Knowledge Base spec.
---

# OpenClaw Knowledge Base

This skill implements the v0.2 MVP from the OpenClaw Knowledge Base spec.

Use it when the task involves:
- Searching `kb/` before answering domain questions
- Proposing reusable knowledge captures for later approval
- Approving or rejecting queued KB entries
- Maintaining canonical entity IDs, provenance, and trust state
- Rebuilding `.kb-index.json`, linting frontmatter, checking stale entries, or inspecting KB health

## MVP Scope

This skill supports the v0.2 record classes only:
- `entity`
- `observation`
- `decision`

Do not create `derived` records in v0.2 unless the user explicitly asks to extend beyond spec.

## Retrieval Contract

Before answering a domain-specific question:
1. Search the KB first. Prefer `./kb search "<query>"` if the CLI is installed; otherwise use `memory_search` over `kb/`.
2. Prioritise sources in this order:
   - own role folder
   - `shared/`
   - personal memory
   - external tools
3. Rank what you find by:
   - `verification`: `user-confirmed` > `system-synced` > `externally-sourced` > `unverified` > `disputed`
   - recency via `_updated_at`
   - record class, with canonical entities over observations for factual queries
4. Cite KB sources when using them.
5. Explicitly flag `unverified` or `disputed` KB content. Never present it as authoritative fact.

## Capture Rules

Default mode is propose-save.

When you discover reusable knowledge:
1. Decide whether it belongs in the KB.
2. Choose the correct `record_class`.
3. Include provenance fields:
   - `source_type`
   - `source_ref`
   - `capture_mode`
   - `verification`
4. Propose the save and wait for confirmation unless the user explicitly wants direct CLI operations.

Use silent auto-capture only for append-only observations in the agent's own role scope. Never auto-capture:
- canonical entity creation or updates
- decisions
- anything shared that other agents will read
- finance, HR, policy, compliance, or pricing claims that would act like a system of record

## Propose-Save Workflow

When the agent should capture something:
1. Check for duplicates first.
2. Summarise what would be saved.
3. Propose the exact path and metadata shape.
4. Ask for approval.
5. On approval, create a queue entry with `./kb propose ...` or write to `kb/_queue/`.
6. Finalise with `./kb approve <queue-path>`.
7. If declined, use `./kb reject <queue-path> "<reason>"`.

Suggested user-facing proposal format:

```text
Proposed KB save
Path: kb/_queue/20260317T101500Z-acme-pricing-update.md
Class: observation
Scope: marketing
Verification: unverified
Source: web / https://example.com/pricing
Entity IDs: [client:acme-corp]
```

## Duplicate And Conflict Handling

Before creating a new `entity`:
1. Search existing KB files by entity name, slug, tags, and known aliases.
2. Check `.kb-index.json` for an existing canonical ID.
3. If a likely duplicate exists, link to it instead of creating another entity.

Treat these as conflicts:
- contradictory claims about the same entity
- a new observation that disagrees with an existing canonical entity
- duplicate entity records for the same subject

When a conflict exists:
1. Create an entry in `kb/_conflicts/` that names both paths, the contradiction, and a suggested resolution.
2. Mark the affected entry `verification: disputed` if appropriate.
3. Do not silently overwrite the older record.

## Canonical IDs

Use global canonical IDs in `{type}:{slug}` format, for example:
- `client:acme-corp`
- `person:sarah-jones`
- `process:client-onboarding`
- `decision:2026-03-16-stripe-over-paddle`

Rules:
- IDs must be globally unique.
- `entity_ids` frontmatter uses canonical IDs.
- Inline references use `[[type:slug]]`.
- Always search for an existing ID before proposing a new entity.

## Frontmatter Contract

Every KB record must include:

```yaml
title:
record_class:
record_type:
entity_ids:
status:
tags:
source_type:
source_ref:
capture_mode:
verification:
scope:
sensitivity:
```

Decisions must also include:

```yaml
supersedes:
evidence:
```

Tooling manages:

```yaml
_created_at:
_updated_at:
_created_by:
_last_edited_by:
_content_hash:
_version:
_last_accessed_at:
```

Never set `verification` above `unverified` for your own new captures.

## Directory Rules

The v0.2 directory model is:

```text
kb/
  shared/
    org/
    people/
    clients/
    processes/
    decisions/
  {role}/
    observations/
    reference/
    decisions/
  _queue/
  _conflicts/
  _archive/
```

Write rules:
- write to `shared/` only for approved shared knowledge
- write observations only to your own role folder
- do not write into another role folder
- queue uncertain or cross-scope changes in `_queue/`

## CLI

The skill ships a `kb` entrypoint:

```bash
./kb init
./kb lint
./kb index
./kb search "acme pricing"
./kb propose observation "Content Snare pricing update" --entity-id client:acme-corp --scope marketing --source-type web --source-ref "https://example.com"
./kb approve kb/_queue/20260317T101500Z-content-snare-pricing-update.md
./kb reject kb/_queue/20260317T101500Z-content-snare-pricing-update.md "not reusable"
./kb review
./kb conflicts
./kb stats
```

## Agent Behaviour Summary

- Search before you answer.
- Cite KB sources when you use them.
- Prefer `user-confirmed` over `unverified`.
- Propose saves by default.
- Do not silently create or edit canonical entities.
- Check for duplicate entities before creation.
- Send contradictions to `_conflicts/`.
- Run `./kb lint` and `./kb index` after bulk edits.
