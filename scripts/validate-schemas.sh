#!/usr/bin/env bash

# Validates every JSON, YAML and TOML file in this repo against the JSON
# Schema it declares, and fails on files that declare none unless they're
# exempt below. CI runs it too.
#
# Declaring a schema: a "$schema" key in JSON, a first-line
# "# yaml-language-server: $schema=<url>" comment in YAML, and a
# "#:schema <url>" comment in TOML (taplo's convention). Editors use the same
# references for completion. Relative references resolve from the file's
# directory; schemas for this repo's own formats live in schemas/.
#
# Sorts after ui.sh on purpose: a full `dotfiles` run installs the validator
# (check-jsonschema) before this runs.

# shellcheck source=lib.sh
source "$(dirname "$0")/lib.sh"

cd "$repo_root" || exit 1

if ! command -v check-jsonschema >/dev/null 2>&1; then
  warn "check-jsonschema not found (rerun: dotfiles ui)"
  exit 1
fi

# Files with no usable schema. Keep the reason, so the list stays honest.
exemption_reason() {
  case "$1" in
    .vscode/*.json) echo "JSONC; VS Code's schemas are built in, not published" ;;
    zed/*.json) echo "JSONC; Zed generates its schemas at runtime" ;;
    claude/desktop-preferences.json) echo "merged into Claude Desktop's preferences as is (a \$schema key would be too); no published schema" ;;
    config/karabiner/karabiner.json) echo "Karabiner publishes no schema" ;;
    config/direnv/direnv.toml) echo "direnv publishes no schema" ;;
    worktrunk/config.toml) echo "Worktrunk publishes no schema" ;;
    mods/*/hooks/hooks.json) echo "no published schema for plugin hook files" ;;
    browsers/firefox.json) echo "Firefox's policies.json; Mozilla publishes no JSON Schema" ;;
    browsers/chrome.json) echo "Chrome policies, written to the registry or a profile key by key; Google publishes no JSON Schema" ;;
    *) return 1 ;;
  esac
}

# shellcheck disable=SC2016 # sed matches a literal $schema
schema_reference() {
  case "$1" in
    *.json | *.jsonc) jq -r '."$schema" // empty' "$1" 2>/dev/null ;;
    *.yml | *.yaml) sed -n '1s/^# yaml-language-server: \$schema=//p' "$1" ;;
    *.toml) sed -n '1s/^#:schema //p' "$1" ;;
  esac
}

checked=0
while IFS= read -r file; do
  schema=$(schema_reference "$file")
  if [[ -z $schema ]]; then
    exemption_reason "$file" >/dev/null ||
      fail "$file declares no schema (add one, or exempt it in $(basename "$0") with a reason)"
    continue
  fi
  case $schema in
    http://* | https://*) ;;
    *) schema="$(dirname "$file")/$schema" ;;
  esac
  against=(--schemafile "$schema")
  # The file is itself a schema. check-jsonschema bundles the JSON Schema
  # drafts, and json-schema.org sometimes refuses downloads from CI.
  if [[ $schema == https://json-schema.org/* ]]; then
    against=(--check-metaschema)
  fi
  if ! output=$(check-jsonschema "${against[@]}" "$file" 2>&1); then
    fail "$file doesn't match $schema"
    printf '    %s\n' "${output//$'\n'/$'\n'    }"
  fi
  checked=$((checked + 1))
done < <(git ls-files '*.json' '*.jsonc' '*.yml' '*.yaml' '*.toml')

if [[ $failures -gt 0 ]]; then
  warn "$failures file(s) failed"
  exit 1
fi

log "$checked files match their schemas"
