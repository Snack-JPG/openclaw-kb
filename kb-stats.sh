#!/usr/bin/env bash

set -euo pipefail

SCRIPT_DIR="$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)"
# shellcheck source=./kb-common.sh
source "$SCRIPT_DIR/kb-common.sh"

[ -d "$KB_DIR" ] || kb_die "kb directory not found at $KB_DIR (run ./kb init first)"

tmp_stats="$(mktemp)"

while IFS= read -r file; do
  [ -n "$file" ] || continue
  rel="${file#$KB_ROOT/}"
  role="$(printf '%s\n' "$rel" | cut -d'/' -f2)"
  if printf '%s\n' "$rel" | grep -q '^kb/shared/'; then
    role="shared"
  fi
  record_class="$(kb_frontmatter_get "$file" "record_class")"
  verification="$(kb_frontmatter_get "$file" "verification")"
  printf '%s|%s|%s\n' "${role:-unknown}" "${record_class:-unknown}" "${verification:-unknown}" >>"$tmp_stats"
done < <(kb_all_markdown_files)

printf 'total entries: '
wc -l <"$tmp_stats" | tr -d ' '

printf '\nby role\n'
cut -d'|' -f1 "$tmp_stats" | sort | uniq -c | awk '{printf "%s %s\n", $2, $1}'

printf '\nby class\n'
cut -d'|' -f2 "$tmp_stats" | sort | uniq -c | awk '{printf "%s %s\n", $2, $1}'

printf '\nby verification\n'
cut -d'|' -f3 "$tmp_stats" | sort | uniq -c | awk '{printf "%s %s\n", $2, $1}'

rm -f "$tmp_stats"
