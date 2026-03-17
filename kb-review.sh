#!/usr/bin/env bash

set -euo pipefail

SCRIPT_DIR="$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)"
# shellcheck source=./kb-common.sh
source "$SCRIPT_DIR/kb-common.sh"

[ -d "$KB_DIR" ] || kb_die "kb directory not found at $KB_DIR (run ./kb init first)"

now_epoch="$(date -u +%s)"
found=0

while IFS= read -r file; do
  [ -n "$file" ] || continue
  record_class="$(kb_frontmatter_get "$file" "record_class")"
  review_days="$(kb_compute_review_days "$record_class")"
  [ -n "$review_days" ] || continue

  updated_at="$(kb_frontmatter_get "$file" "_updated_at")"
  updated_epoch="$(kb_epoch_from_iso "$updated_at")"
  [ "$updated_epoch" -gt 0 ] || continue

  age_days=$(( (now_epoch - updated_epoch) / 86400 ))
  if [ "$age_days" -gt "$review_days" ]; then
    found=1
    printf '%s | %s | %s days old | review every %s days\n' \
      "${file#$KB_ROOT/}" \
      "$record_class" \
      "$age_days" \
      "$review_days"
  fi
done < <(kb_all_markdown_files)

if [ "$found" -eq 0 ]; then
  printf 'no entries past review date\n'
fi
