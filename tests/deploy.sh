#!/usr/bin/env bash

# Tests for deploying files (deploy_file/deploy_dir) and for run_quietly in
# scripts/lib.sh, against a throwaway home directory.
# Usage: bash tests/deploy.sh

lib="$(cd "$(dirname "$0")/.." && pwd)/scripts/lib.sh"
failures=0

# in_lib COMMAND [ARG...]: run one lib.sh function the way a script would, with
# $HOME pointing at the throwaway home.
in_lib() {
  HOME="$work/home" DOTFILES_DEPLOY_MANIFEST="$work/deployed.tsv" \
    bash -c 'source "$1"; shift; "$@"' in_lib "$lib" "$@"
}

expect() {
  if [[ $2 != "$3" ]]; then
    echo "FAIL: $1: expected '$3', got '$2'"
    failures=$((failures + 1))
  fi
}

new_workdir() {
  work=$(mktemp -d)
  mkdir -p "$work/repo/app" "$work/home"
}

test_new_file_is_copied_and_reported() {
  new_workdir
  echo "set number" >"$work/repo/.vimrc"

  output=$(in_lib deploy_file "$work/repo/.vimrc" "$work/home/.vimrc")

  # shellcheck disable=SC2088 # the literal ~ the script prints
  expect "new file: output" "$output" "  + ~/.vimrc"
  expect "new file: content" "$(cat "$work/home/.vimrc")" "set number"
}

test_identical_file_is_quiet_and_not_backed_up() {
  new_workdir
  echo "set number" | tee "$work/repo/.vimrc" >"$work/home/.vimrc"

  output=$(in_lib deploy_file "$work/repo/.vimrc" "$work/home/.vimrc")

  expect "identical file: output" "$output" ""
  expect "identical file: backups" "$(ls "$work/home/.dotfiles-backup" 2>/dev/null)" ""
}

test_changed_file_is_backed_up() {
  new_workdir
  echo "new" >"$work/repo/.vimrc"
  echo "old" >"$work/home/.vimrc"

  output=$(in_lib deploy_file "$work/repo/.vimrc" "$work/home/.vimrc")

  expect "changed file: output" "$output" "  ~ ~/.vimrc"
  expect "changed file: content" "$(cat "$work/home/.vimrc")" "new"
  expect "changed file: backup" "$(cat "$work"/home/.dotfiles-backup/*/.vimrc)" "old"
}

test_missing_executable_bit_is_restored() {
  new_workdir
  echo "#!/bin/sh" | tee "$work/repo/tool" >"$work/home/tool"
  chmod +x "$work/repo/tool"

  in_lib deploy_file "$work/repo/tool" "$work/home/tool" >/dev/null

  expect "executable bit" "$([[ -x $work/home/tool ]] && echo yes)" "yes"
}

test_symlink_to_the_repo_becomes_a_copy() {
  new_workdir
  echo "set number" >"$work/repo/.vimrc"
  ln -s "$work/repo/.vimrc" "$work/home/.vimrc"

  in_lib deploy_file "$work/repo/.vimrc" "$work/home/.vimrc" >/dev/null

  expect "symlink replaced" "$([[ -L $work/home/.vimrc ]] || echo copy)" "copy"
}

test_directory_reports_only_what_differs() {
  new_workdir
  mkdir "$work/home/app"
  echo "same" | tee "$work/repo/app/same" >"$work/home/app/same"
  echo "new" >"$work/repo/app/changed"
  echo "old" >"$work/home/app/changed"
  echo "stale" >"$work/home/app/stale"

  output=$(in_lib deploy_dir "$work/repo/app" "$work/home/app")

  expect "directory: output" "$output" "$(printf '  - ~/app/stale\n  ~ ~/app/changed')"
  expect "directory: matches the repo" "$(diff -r "$work/repo/app" "$work/home/app")" ""
  expect "directory: backs up only what it replaced" \
    "$(cd "$work"/home/.dotfiles-backup/*/app && echo *)" "changed stale"
}

test_symlinked_directory_becomes_a_copy() {
  new_workdir
  echo "same" >"$work/repo/app/same"
  ln -s "$work/repo/app" "$work/home/app"

  in_lib deploy_dir "$work/repo/app" "$work/home/app" >/dev/null

  expect "directory symlink replaced" "$([[ -L $work/home/app ]] || cat "$work/home/app/same")" "same"
  expect "directory symlink: repo untouched" "$(cat "$work/repo/app/same")" "same"
}

test_file_that_became_a_directory_is_replaced() {
  new_workdir
  mkdir "$work/home/app" "$work/repo/app/theme"
  echo "new" >"$work/repo/app/theme/dark"
  echo "old" >"$work/home/app/theme"

  in_lib deploy_dir "$work/repo/app" "$work/home/app" >/dev/null

  expect "file became a directory" "$(cat "$work/home/app/theme/dark")" "new"
}

test_dry_run_reports_without_changing() {
  new_workdir
  echo "new" >"$work/repo/.vimrc"
  echo "old" >"$work/home/.vimrc"

  output=$(dry=2 in_lib deploy_file "$work/repo/.vimrc" "$work/home/.vimrc")

  expect "dry run: output" "$output" "  ~ ~/.vimrc"
  expect "dry run: content" "$(cat "$work/home/.vimrc")" "old"
}

test_write_file_replaces_content_and_keeps_the_mode() {
  new_workdir
  echo "old" >"$work/home/config.toml"
  chmod 600 "$work/home/config.toml"

  output=$(echo "new" | in_lib write_file "$work/home/config.toml")

  expect "write_file: output" "$output" "  ~ ~/config.toml"
  expect "write_file: content" "$(cat "$work/home/config.toml")" "new"
  expect "write_file: backup" "$(cat "$work"/home/.dotfiles-backup/*/config.toml)" "old"
  # shellcheck disable=SC2012 # ls is the portable way to read a mode
  expect "write_file: mode" "$(ls -l "$work/home/config.toml" | cut -c1-10)" "-rw-------"
}

test_write_file_refuses_empty_input() {
  new_workdir
  echo "old" >"$work/home/config.toml"

  in_lib write_file "$work/home/config.toml" </dev/null >/dev/null
  status=$?

  expect "empty input: status" "$status" "1"
  expect "empty input: content" "$(cat "$work/home/config.toml")" "old"
}

test_run_quietly_hides_a_success() {
  new_workdir

  output=$(in_lib run_quietly echo "all good")

  expect "quiet success" "$output" ""
}

test_run_quietly_shows_a_failure() {
  new_workdir

  output=$(in_lib run_quietly sh -c 'echo broken; exit 3')
  status=$?

  expect "quiet failure: output" "$output" \
    "$(printf '  ! Failed (exit 3): sh -c echo broken; exit 3\n    broken')"
  expect "quiet failure: status" "$status" "3"
}

test_run_quietly_shortens_a_long_failure() {
  new_workdir

  output=$(TMPDIR="$work" in_lib run_quietly sh -c 'seq 1 100; exit 1')

  expect "long failure: first line shown" "$(sed -n 3p <<<"$output")" "    81"
  expect "long failure: last line shown" "$(tail -n 1 <<<"$output")" "    100"
  expect "long failure: full log" "$(wc -l <"$(echo "$work"/dotfiles-output.*)" | tr -d ' ')" "100"
}

test_verbose_shows_up_to_date_files() {
  new_workdir
  echo "set number" | tee "$work/repo/.vimrc" >"$work/home/.vimrc"

  output=$(verbose=1 in_lib deploy_file "$work/repo/.vimrc" "$work/home/.vimrc")

  expect "verbose" "$output" "  . ~/.vimrc"
}

for test in $(declare -F | awk '$3 ~ /^test_/ { print $3 }'); do
  "$test"
  rm -rf "$work"
done

if [[ $failures -gt 0 ]]; then
  echo "$failures check(s) failed"
  exit 1
fi
echo "All deploy tests passed"
