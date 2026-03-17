#!/usr/bin/env bash

set -euo pipefail

SCRIPT_DIR="$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)"
# shellcheck source=./kb-common.sh
source "$SCRIPT_DIR/kb-common.sh"

[ -d "$KB_DIR" ] || kb_die "kb directory not found at $KB_DIR (run ./kb init first)"

tmp_entities="$(mktemp)"
tmp_refs="$(mktemp)"

while IFS= read -r file; do
  [ -n "$file" ] || continue
  rel="${file#$KB_DIR/}"
  record_class="$(kb_frontmatter_get "$file" "record_class")"

  if [ "$record_class" = "entity" ]; then
    while IFS= read -r entity_id; do
      [ -n "$entity_id" ] && printf '%s|%s\n' "$entity_id" "$rel" >>"$tmp_entities"
    done < <(kb_frontmatter_list "$file" "entity_ids")
  fi

  while IFS= read -r entity_id; do
    [ -n "$entity_id" ] && printf '%s|%s\n' "$entity_id" "$rel" >>"$tmp_refs"
  done < <(kb_frontmatter_list "$file" "entity_ids")

  while IFS= read -r inline_ref; do
    [ -n "$inline_ref" ] && printf '%s|%s\n' "$inline_ref" "$rel" >>"$tmp_refs"
  done < <(kb_inline_refs "$file")
done < <(kb_all_markdown_files)

index_tmp="$(mktemp)"
{
  printf '{\n'
  printf '  "generated_at": "%s",\n' "$(kb_now_utc)"
  printf '  "entities": {\n'
  first_entity=1
  if [ -s "$tmp_entities" ]; then
    while IFS='|' read -r entity_id path; do
      [ -n "$entity_id" ] || continue
      if [ $first_entity -eq 0 ]; then
        printf ',\n'
      fi
      first_entity=0
      printf '    "%s": {\n' "$entity_id"
      printf '      "path": "%s",\n' "$path"
      printf '      "aliases": [],\n'
      printf '      "referenced_by": ['
      first_ref=1
      if [ -s "$tmp_refs" ]; then
        while IFS= read -r ref_path; do
          [ -n "$ref_path" ] || continue
          if [ "$ref_path" = "$path" ]; then
            continue
          fi
          if [ $first_ref -eq 0 ]; then
            printf ', '
          fi
          first_ref=0
          printf '"%s"' "$ref_path"
        done < <(awk -F'|' -v entity_id="$entity_id" '$1 == entity_id {print $2}' "$tmp_refs" | sort -u)
      fi
      printf ']\n'
      printf '    }'
    done < <(sort -u "$tmp_entities")
  fi
  printf '\n  }\n'
  printf '}\n'
} >"$index_tmp"

if kb_has_cmd jq; then
  jq '.' "$index_tmp" >"$KB_DIR/.kb-index.json"
else
  kb_warn "jq not installed; writing raw JSON without pretty validation"
  cp "$index_tmp" "$KB_DIR/.kb-index.json"
fi

rm -f "$tmp_entities" "$tmp_refs" "$index_tmp"
printf 'rebuilt index: %s\n' "$KB_DIR/.kb-index.json"
