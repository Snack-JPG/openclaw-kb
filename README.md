# OpenClaw Knowledge Base Skill

This repository contains a production-oriented v0.2 MVP for the OpenClaw markdown Knowledge Base defined in `SPEC.md`.

It includes:
- `SKILL.md` with the agent workflow and guardrails
- `.kb-config.yaml` as the default single-agent config template
- `kb` as the main CLI
- `kb-init.sh`, `kb-lint.sh`, `kb-index.sh`, `kb-review.sh`, `kb-stats.sh`
- example records for `entity`, `observation`, and `decision`

## Requirements

- `bash`
- `find`, `awk`, `sed`, `grep`, `date`
- `yq` is recommended for robust YAML parsing
- `jq` is recommended for JSON validation and pretty printing

If `yq` or `jq` are missing, the scripts keep working in a degraded mode:
- config parsing falls back to simple shell parsing
- JSON output is written without `jq` validation
- linting still runs against the expected inline frontmatter style used by the examples and generated files

## Install

From a target workspace, invoke the script by path or put it on `PATH`. Do not run `./kb init` from this repository root, because this repository already contains the `kb` executable and the managed KB data directory is also named `kb/`.

```bash
chmod +x /private/tmp/kb-skill/kb /private/tmp/kb-skill/kb-common.sh /private/tmp/kb-skill/kb-init.sh /private/tmp/kb-skill/kb-lint.sh /private/tmp/kb-skill/kb-index.sh /private/tmp/kb-skill/kb-review.sh /private/tmp/kb-skill/kb-stats.sh
mkdir -p /tmp/openclaw-kb-demo
cd /tmp/openclaw-kb-demo
/private/tmp/kb-skill/kb init
```

That creates:

```text
kb/
  .kb-config.yaml
  .kb-index.json
  shared/
  marketing/
  _queue/
  _conflicts/
  _archive/
```

The initial role comes from `.kb-config.yaml`. In the provided template it is `marketing`.

## Configuration

Copy `/private/tmp/kb-skill/.kb-config.yaml` into the target workspace root if you want to customize settings before initialization. Edit `.kb-config.yaml` before or after `kb init` to set:
- org name and industry
- agent ID and role
- role access
- lifecycle review periods
- search engine preference

The CLI looks for config in this order:
1. `./.kb-config.yaml`
2. `./kb/.kb-config.yaml`

## Command Reference

```bash
./kb init [role]
./kb lint
./kb index
./kb search "<query>"
./kb propose <entity|observation|decision> "<title>" [flags]
./kb approve <queue-path>
./kb reject <queue-path> [reason]
./kb review
./kb conflicts
./kb stats
```

### `kb propose`

Supported flags:

```bash
--entity-id <canonical-id>
--record-type <type>
--scope <shared|role>
--source-type <meeting|email|web|crm|document|user-statement|inference>
--source-ref <structured-ref>
--capture-mode <verbatim|summary|extraction|inference>
--sensitivity <public|internal|restricted>
--status <draft|active|superseded|archived|disputed>
```

Example:

```bash
./kb propose observation "Content Snare pricing update" \
  --entity-id client:acme-corp \
  --scope marketing \
  --record-type research \
  --source-type web \
  --source-ref "https://contentsnare.com/pricing"
```

Approve the queued file with:

```bash
./kb approve kb/_queue/<timestamp>-content-snare-pricing-update.md
```

## Workflow

1. Search the KB before answering a domain question.
2. If new reusable knowledge appears, propose a save.
3. Approve or reject the queued record.
4. Run `./kb lint` after manual edits.
5. Rebuild the index with `./kb index` if you changed entity IDs or cross-references.

## Notes On MVP Boundaries

This implementation follows the v0.2 MVP:
- only `entity`, `observation`, and `decision` records are supported
- propose-save is the default workflow
- observations are the only class intended for silent capture
- duplicate handling is basic and centered on canonical ID collisions
- `kb search` delegates to `memory_search` if present and falls back to text search otherwise

`derived` records, multi-agent coordination, auto-approve rules, and automated review enforcement remain out of scope for v0.2.
