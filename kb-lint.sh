#!/usr/bin/env bash

set -euo pipefail

SCRIPT_DIR="$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)"
# shellcheck source=./kb-common.sh
source "$SCRIPT_DIR/kb-common.sh"

[ -d "$KB_DIR" ] || kb_die "kb directory not found at $KB_DIR (run ./kb init first)"

required_common=(
  title
  record_class
  record_type
  entity_ids
  status
  tags
  source_type
  source_ref
  capture_mode
  verification
  scope
  sensitivity
)

required_decision=(
  supersedes
  evidence
)

errors=0
tmp_defined="$(mktemp)"
kb_entity_ids_defined | sort -u >"$tmp_defined"

while IFS= read -r file; do
  [ -n "$file" ] || continue
  rel="${file#$KB_ROOT/}"

  if ! head -n 1 "$file" | grep -qx -- '---'; then
    printf 'missing frontmatter: %s\n' "$rel" >&2
    errors=$((errors + 1))
    continue
  fi

  for key in "${required_common[@]}"; do
    value="$(kb_frontmatter_get "$file" "$key")"
    if [ -z "$value" ] && [ "$key" != "entity_ids" ] && [ "$key" != "tags" ]; then
      printf 'missing required field %s: %s\n' "$key" "$rel" >&2
      errors=$((errors + 1))
    fi
  done

  if [ -z "$(kb_frontmatter_get "$file" "entity_ids")" ]; then
    printf 'missing required field entity_ids: %s\n' "$rel" >&2
    errors=$((errors + 1))
  fi

  if [ -z "$(kb_frontmatter_get "$file" "tags")" ]; then
    printf 'missing required field tags: %s\n' "$rel" >&2
    errors=$((errors + 1))
  fi

  record_class="$(kb_frontmatter_get "$file" "record_class")"
  case "$record_class" in
    entity|observation|decision) ;;
    *)
      printf 'unsupported record_class %s: %s\n' "${record_class:-<empty>}" "$rel" >&2
      errors=$((errors + 1))
      ;;
  esac

  verification="$(kb_frontmatter_get "$file" "verification")"
  case "$verification" in
    unverified|user-confirmed|system-synced|externally-sourced|disputed) ;;
    *)
      printf 'invalid verification %s: %s\n' "${verification:-<empty>}" "$rel" >&2
      errors=$((errors + 1))
      ;;
  esac

  if [ "$record_class" = "decision" ]; then
    for key in "${required_decision[@]}"; do
      if ! kb_frontmatter_has_key "$file" "$key"; then
        printf 'missing decision field %s: %s\n' "$key" "$rel" >&2
        errors=$((errors + 1))
      fi
    done
  fi

  while IFS= read -r entity_id; do
    [ -n "$entity_id" ] || continue
    if ! grep -Fqx -- "$entity_id|$rel" "$tmp_defined" && ! awk -F'|' -v entity_id="$entity_id" '$1 == entity_id {found=1} END {exit found ? 0 : 1}' "$tmp_defined"; then
      printf 'orphaned entity_id %s: %s\n' "$entity_id" "$rel" >&2
      errors=$((errors + 1))
    fi
  done < <(kb_frontmatter_list "$file" "entity_ids")

  kb_inject_system_metadata "$file"
done < <(kb_all_markdown_files)

duplicate_ids="$(cut -d'|' -f1 "$tmp_defined" | sort | uniq -d || true)"
if [ -n "$duplicate_ids" ]; then
  while IFS= read -r dup; do
    [ -n "$dup" ] || continue
    printf 'duplicate canonical ID %s\n' "$dup" >&2
    awk -F'|' -v dup="$dup" '$1 == dup {printf "  - %s\n", $2}' "$tmp_defined" >&2
    errors=$((errors + 1))
  done <<<"$duplicate_ids"
fi

rm -f "$tmp_defined"

"$SCRIPT_DIR/kb-index.sh" >/dev/null

if [ "$errors" -gt 0 ]; then
  printf 'lint failed with %s issue(s)\n' "$errors" >&2
  exit 1
fi

printf 'lint passed\n'
