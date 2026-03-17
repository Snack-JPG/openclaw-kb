#!/usr/bin/env bash

set -euo pipefail

SCRIPT_DIR="$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)"
# shellcheck source=./kb-common.sh
source "$SCRIPT_DIR/kb-common.sh"

role="${1:-$(kb_default_role)}"
[ -n "$role" ] || role="marketing"

mkdir -p "$KB_DIR"
mkdir -p \
  "$KB_DIR/shared/org" \
  "$KB_DIR/shared/people" \
  "$KB_DIR/shared/clients" \
  "$KB_DIR/shared/processes" \
  "$KB_DIR/shared/decisions" \
  "$KB_DIR/$role/observations" \
  "$KB_DIR/$role/reference" \
  "$KB_DIR/$role/decisions" \
  "$KB_DIR/_queue" \
  "$KB_DIR/_conflicts" \
  "$KB_DIR/_archive"

if [ ! -f "$KB_DIR/.kb-config.yaml" ]; then
  if [ -f "$KB_CONFIG" ]; then
    cp "$KB_CONFIG" "$KB_DIR/.kb-config.yaml"
  elif [ -f "$KB_TEMPLATE_CONFIG" ]; then
    cp "$KB_TEMPLATE_CONFIG" "$KB_DIR/.kb-config.yaml"
  else
    kb_warn "no config template found; created directories only"
  fi
fi

if [ ! -f "$KB_DIR/.kb-index.json" ]; then
  printf '{\n  "generated_at": "",\n  "entities": {}\n}\n' >"$KB_DIR/.kb-index.json"
fi

printf 'initialized knowledge base at %s\n' "$KB_DIR"
printf 'active role: %s\n' "$role"
