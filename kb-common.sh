#!/usr/bin/env bash

set -euo pipefail

KB_COMMON_DIR="$(CDPATH= cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
KB_WORK_ROOT="${KB_WORK_ROOT:-$PWD}"
KB_TEMPLATE_CONFIG="${KB_TEMPLATE_CONFIG:-$KB_COMMON_DIR/.kb-config.yaml}"

kb_now_utc() {
  date -u +"%Y-%m-%dT%H:%M:%SZ"
}

kb_has_cmd() {
  command -v "$1" >/dev/null 2>&1
}

kb_warn() {
  printf 'warning: %s\n' "$*" >&2
}

kb_die() {
  printf 'error: %s\n' "$*" >&2
  exit 1
}

kb_slugify() {
  printf '%s' "$*" | tr '[:upper:]' '[:lower:]' | sed -E 's/[^a-z0-9]+/-/g; s/^-+//; s/-+$//; s/-{2,}/-/g'
}

kb_sha256() {
  local target="$1"
  if kb_has_cmd sha256sum; then
    sha256sum "$target" | awk '{print $1}'
  elif kb_has_cmd shasum; then
    shasum -a 256 "$target" | awk '{print $1}'
  elif kb_has_cmd openssl; then
    openssl dgst -sha256 "$target" | awk '{print $NF}'
  else
    kb_die "sha256 tool not available (need sha256sum, shasum, or openssl)"
  fi
}

kb_find_root() {
  local probe="$KB_WORK_ROOT"
  while [ "$probe" != "/" ]; do
    if [ -f "$probe/.kb-config.yaml" ] || [ -d "$probe/kb" ] || [ -f "$probe/kb/.kb-config.yaml" ]; then
      printf '%s\n' "$probe"
      return 0
    fi
    probe="$(dirname "$probe")"
  done
  printf '%s\n' "$KB_WORK_ROOT"
}

KB_ROOT="${KB_ROOT:-$(kb_find_root)}"
KB_DIR="${KB_DIR:-$KB_ROOT/kb}"
KB_CONFIG="${KB_CONFIG:-}"
if [ -z "$KB_CONFIG" ]; then
  if [ -f "$KB_ROOT/.kb-config.yaml" ]; then
    KB_CONFIG="$KB_ROOT/.kb-config.yaml"
  else
    KB_CONFIG="$KB_DIR/.kb-config.yaml"
  fi
fi

kb_config_value() {
  local expr="$1"
  if [ -f "$KB_CONFIG" ] && kb_has_cmd yq; then
    yq -r "$expr // \"\"" "$KB_CONFIG" 2>/dev/null || true
    return 0
  fi

  case "$expr" in
    '.version')
      awk -F': *' '$1 == "version" {print $2; exit}' "$KB_CONFIG" 2>/dev/null || true
      ;;
    '.org.name')
      awk '
        /^org:/ {in_org=1; next}
        in_org && /^[^[:space:]]/ {in_org=0}
        in_org && /^[[:space:]]+name:/ {sub(/^[^:]+:[[:space:]]*/, "", $0); gsub(/^"|"$/, "", $0); print; exit}
      ' "$KB_CONFIG" 2>/dev/null || true
      ;;
    '.capture.default_mode')
      awk '
        /^capture:/ {in_capture=1; next}
        in_capture && /^[^[:space:]]/ {in_capture=0}
        in_capture && /^[[:space:]]+default_mode:/ {sub(/^[^:]+:[[:space:]]*/, "", $0); print; exit}
      ' "$KB_CONFIG" 2>/dev/null || true
      ;;
    *)
      true
      ;;
  esac
}

kb_first_role() {
  if [ -f "$KB_CONFIG" ] && kb_has_cmd yq; then
    yq -r '.roles | keys | .[0] // ""' "$KB_CONFIG" 2>/dev/null || true
    return 0
  fi
  awk '
    /^roles:/ {in_roles=1; next}
    in_roles && /^[^[:space:]]/ {in_roles=0}
    in_roles && /^[[:space:]]{2}[a-zA-Z0-9_-]+:/ {
      gsub(/^[[:space:]]+/, "", $1)
      sub(/:$/, "", $1)
      print $1
      exit
    }
  ' "$KB_CONFIG" 2>/dev/null || true
}

kb_first_agent_id() {
  if [ -f "$KB_CONFIG" ] && kb_has_cmd yq; then
    yq -r '.agents | keys | .[0] // ""' "$KB_CONFIG" 2>/dev/null || true
    return 0
  fi
  awk '
    /^agents:/ {in_agents=1; next}
    in_agents && /^[^[:space:]]/ {in_agents=0}
    in_agents && /^[[:space:]]{2}[a-zA-Z0-9_.-]+:/ {
      gsub(/^[[:space:]]+/, "", $1)
      sub(/:$/, "", $1)
      print $1
      exit
    }
  ' "$KB_CONFIG" 2>/dev/null || true
}

kb_default_role() {
  if [ -n "${KB_ROLE:-}" ]; then
    printf '%s\n' "$KB_ROLE"
    return 0
  fi
  kb_first_role
}

kb_default_agent() {
  if [ -n "${KB_AGENT_ID:-}" ]; then
    printf '%s\n' "$KB_AGENT_ID"
    return 0
  fi
  kb_first_agent_id
}

kb_frontmatter() {
  local file="$1"
  awk '
    NR == 1 && $0 == "---" {in_fm=1; next}
    in_fm && $0 == "---" {exit}
    in_fm {print}
  ' "$file"
}

kb_body() {
  local file="$1"
  awk '
    NR == 1 && $0 == "---" {in_fm=1; next}
    in_fm && $0 == "---" {in_fm=0; next}
    !in_fm {print}
  ' "$file"
}

kb_frontmatter_get() {
  local file="$1"
  local key="$2"
  local value=""

  if [ ! -f "$file" ]; then
    return 0
  fi

  if kb_has_cmd yq; then
    value="$(kb_frontmatter "$file" | yq -r ".${key} // \"\"" 2>/dev/null || true)"
  fi

  if [ -z "$value" ]; then
    value="$(awk -v key="$key" '
      NR == 1 && $0 == "---" {in_fm=1; next}
      in_fm && $0 == "---" {exit}
      in_fm && $0 ~ "^" key ":" {
        sub("^[^:]+:[[:space:]]*", "", $0)
        print
        exit
      }
    ' "$file" | sed -E 's/^"(.*)"$/\1/' || true)"
  fi

  printf '%s\n' "$value"
}

kb_frontmatter_has_key() {
  local file="$1"
  local key="$2"
  awk -v key="$key" '
    NR == 1 && $0 == "---" {in_fm=1; next}
    in_fm && $0 == "---" {exit}
    in_fm && $0 ~ "^" key ":" {found=1; exit}
    END {exit found ? 0 : 1}
  ' "$file"
}

kb_frontmatter_list() {
  local file="$1"
  local key="$2"
  local raw
  raw="$(kb_frontmatter_get "$file" "$key")"
  raw="${raw#[}"
  raw="${raw%]}"
  printf '%s\n' "$raw" | tr ',' '\n' | sed -E 's/^[[:space:]]+//; s/[[:space:]]+$//; s/^"(.*)"$/\1/' | sed '/^$/d'
}

kb_inline_refs() {
  local file="$1"
  grep -o '\[\[[^]]\+\]\]' "$file" 2>/dev/null | sed -E 's/^\[\[//; s/\]\]$//' || true
}

kb_escape_replacement() {
  printf '%s' "$1" | sed -e 's/[&/\]/\\&/g'
}

kb_set_frontmatter_key() {
  local file="$1"
  local key="$2"
  local value="$3"
  local tmp
  tmp="$(mktemp)"
  awk -v key="$key" -v value="$value" '
    NR == 1 && $0 == "---" {print; in_fm=1; next}
    in_fm && $0 == "---" {
      if (!seen) {
        print key ": " value
      }
      print
      in_fm=0
      next
    }
    in_fm && $0 ~ "^" key ":" {
      print key ": " value
      seen=1
      next
    }
    {print}
  ' "$file" >"$tmp"
  mv "$tmp" "$file"
}

kb_append_frontmatter_key() {
  local file="$1"
  local key="$2"
  local value="$3"
  if [ -n "$(kb_frontmatter_get "$file" "$key")" ]; then
    return 0
  fi
  kb_set_frontmatter_key "$file" "$key" "$value"
}

kb_render_array() {
  if [ "$#" -eq 0 ]; then
    printf '[]\n'
    return 0
  fi
  local first=1
  printf '['
  for item in "$@"; do
    if [ $first -eq 0 ]; then
      printf ', '
    fi
    first=0
    printf '%s' "$item"
  done
  printf ']\n'
}

kb_compute_review_days() {
  local record_class="$1"
  if [ -f "$KB_CONFIG" ] && kb_has_cmd yq; then
    yq -r ".lifecycle.review_cycles.${record_class} // \"\"" "$KB_CONFIG" 2>/dev/null || true
    return 0
  fi
  awk -v klass="$record_class" '
    /^lifecycle:/ {in_lifecycle=1; next}
    in_lifecycle && /^[^[:space:]]/ {in_lifecycle=0}
    in_lifecycle && /^[[:space:]]+review_cycles:/ {in_cycles=1; next}
    in_cycles && /^[[:space:]]{2}[a-zA-Z0-9_-]+:/ {
      gsub(/^[[:space:]]+/, "", $1)
      key=$1
      sub(/:$/, "", key)
      if (key == klass) {
        sub(/^[^:]+:[[:space:]]*/, "", $0)
        if ($0 == "null") {
          print ""
        } else {
          print $0
        }
        exit
      }
    }
  ' "$KB_CONFIG" 2>/dev/null || true
}

kb_epoch_from_iso() {
  local value="$1"
  if [ -z "$value" ]; then
    printf '0\n'
    return 0
  fi
  if date -u -d "$value" +%s >/dev/null 2>&1; then
    date -u -d "$value" +%s
  else
    date -j -u -f "%Y-%m-%dT%H:%M:%SZ" "$value" +%s 2>/dev/null || printf '0\n'
  fi
}

kb_inject_system_metadata() {
  local file="$1"
  local agent
  local now
  local created_at
  local version
  local hash_tmp
  local hash

  agent="${2:-$(kb_default_agent)}"
  now="$(kb_now_utc)"
  created_at="$(kb_frontmatter_get "$file" "_created_at")"
  version="$(kb_frontmatter_get "$file" "_version")"

  if [ -z "$created_at" ]; then
    kb_append_frontmatter_key "$file" "_created_at" "$now"
  fi
  kb_set_frontmatter_key "$file" "_updated_at" "$now"
  kb_append_frontmatter_key "$file" "_created_by" "${agent:-unknown-agent}"
  kb_set_frontmatter_key "$file" "_last_edited_by" "${agent:-unknown-agent}"
  kb_append_frontmatter_key "$file" "_version" "${version:-1}"
  kb_append_frontmatter_key "$file" "_last_accessed_at" "$now"

  hash_tmp="$(mktemp)"
  awk '
    NR == 1 && $0 == "---" {print; in_fm=1; next}
    in_fm && $0 == "---" {print; in_fm=0; next}
    in_fm && /^_content_hash:/ {next}
    {print}
  ' "$file" >"$hash_tmp"
  hash="sha256:$(kb_sha256 "$hash_tmp")"
  rm -f "$hash_tmp"
  kb_set_frontmatter_key "$file" "_content_hash" "$hash"
}

kb_record_destination() {
  local file="$1"
  local record_class record_type scope role slug first_entity entity_type date_prefix

  record_class="$(kb_frontmatter_get "$file" "record_class")"
  record_type="$(kb_frontmatter_get "$file" "record_type")"
  scope="$(kb_frontmatter_get "$file" "scope")"
  role="$(kb_default_role)"
  slug="$(kb_slugify "$(kb_frontmatter_get "$file" "title")")"
  date_prefix="$(date -u +"%Y-%m-%d")"
  first_entity="$(kb_frontmatter_list "$file" "entity_ids" | head -n 1)"
  entity_type="${first_entity%%:*}"

  case "$record_class" in
    entity)
      case "$entity_type" in
        person) printf '%s/shared/people/%s.md\n' "$KB_DIR" "$slug" ;;
        process) printf '%s/shared/processes/%s.md\n' "$KB_DIR" "$slug" ;;
        *) printf '%s/shared/clients/%s.md\n' "$KB_DIR" "$slug" ;;
      esac
      ;;
    observation)
      printf '%s/%s/observations/%s-%s.md\n' "$KB_DIR" "${scope:-$role}" "$date_prefix" "$slug"
      ;;
    decision)
      if [ "$scope" = "shared" ] || [ -z "$scope" ]; then
        printf '%s/shared/decisions/%s-%s.md\n' "$KB_DIR" "$date_prefix" "$slug"
      else
        printf '%s/%s/decisions/%s-%s.md\n' "$KB_DIR" "$scope" "$date_prefix" "$slug"
      fi
      ;;
    *)
      kb_die "unsupported record_class: ${record_class:-unknown}"
      ;;
  esac
}

kb_all_markdown_files() {
  if [ ! -d "$KB_DIR" ]; then
    return 0
  fi
  find "$KB_DIR" -type f -name '*.md' ! -path '*/_archive/*' | sort
}

kb_entity_ids_defined() {
  local file id record_class
  while IFS= read -r file; do
    [ -n "$file" ] || continue
    record_class="$(kb_frontmatter_get "$file" "record_class")"
    [ "$record_class" = "entity" ] || continue
    while IFS= read -r id; do
      [ -n "$id" ] && printf '%s|%s\n' "$id" "${file#$KB_DIR/}"
    done < <(kb_frontmatter_list "$file" "entity_ids")
  done < <(kb_all_markdown_files)
}
