#!/usr/bin/env bash

# Tests for the drift detection in scripts/lib.sh (note_deploy/finish_deploy)
# and the direnv.toml merge that keeps it quiet (merge_direnv_config).
# Each test plays out a few `dotfiles env` runs against a throwaway directory.
# Usage: bash tests/drift.sh

lib="$(cd "$(dirname "$0")/.." && pwd)/scripts/lib.sh"
failures=0

# sync REPO_FILE HOME_FILE [AFTER_COPY]: one env run deploying a single file,
# the way env.sh's copy_file does. AFTER_COPY is a command run between the copy
# and finish_deploy, standing in for the private layer. Prints the run's log.
sync() {
  DOTFILES_DEPLOY_MANIFEST="$work/deployed.tsv" bash -c '
    source "$1"
    note_deploy "$3" "$2"
    if [[ $dry == "0" ]]; then
      cp "$2" "$3"
      eval "$4"
    fi
    finish_deploy
  ' sync "$lib" "$1" "$2" "${3:-}"
}

expect_warning() {
  if [[ $2 != *"Warning: these were edited in place"*"$work/home/.vimrc"* ]]; then
    echo "FAIL: $1: expected a drift warning for .vimrc, got: ${2:-<nothing>}"
    failures=$((failures + 1))
  fi
}

expect_quiet() {
  if [[ -n $2 ]]; then
    echo "FAIL: $1: expected no output, got: $2"
    failures=$((failures + 1))
  fi
}

new_workdir() {
  work=$(mktemp -d)
  mkdir "$work/repo" "$work/home"
}

test_first_sync_over_an_existing_file_is_quiet() {
  new_workdir
  echo "set number" >"$work/repo/.vimrc"
  echo "set mouse=a" >"$work/home/.vimrc"

  output=$(sync "$work/repo/.vimrc" "$work/home/.vimrc")

  expect_quiet "first sync" "$output"
}

test_repo_change_alone_is_quiet() {
  new_workdir
  echo "set number" >"$work/repo/.vimrc"
  sync "$work/repo/.vimrc" "$work/home/.vimrc"
  echo "set relativenumber" >"$work/repo/.vimrc"

  output=$(sync "$work/repo/.vimrc" "$work/home/.vimrc")

  expect_quiet "repo change" "$output"
}

test_edit_in_home_warns() {
  new_workdir
  echo "set number" >"$work/repo/.vimrc"
  sync "$work/repo/.vimrc" "$work/home/.vimrc"
  echo "set mouse=a" >>"$work/home/.vimrc"

  output=$(sync "$work/repo/.vimrc" "$work/home/.vimrc")

  expect_warning "edit in home" "$output"
}

test_edit_in_home_warns_only_once() {
  new_workdir
  echo "set number" >"$work/repo/.vimrc"
  sync "$work/repo/.vimrc" "$work/home/.vimrc"
  echo "set mouse=a" >>"$work/home/.vimrc"
  sync "$work/repo/.vimrc" "$work/home/.vimrc" >/dev/null

  output=$(sync "$work/repo/.vimrc" "$work/home/.vimrc")

  expect_quiet "sync after a warning" "$output"
}

test_edit_ported_to_the_repo_is_quiet() {
  new_workdir
  echo "set number" >"$work/repo/.vimrc"
  sync "$work/repo/.vimrc" "$work/home/.vimrc"
  echo "set mouse=a" >>"$work/home/.vimrc"
  echo "set mouse=a" >>"$work/repo/.vimrc"

  output=$(sync "$work/repo/.vimrc" "$work/home/.vimrc")

  expect_quiet "ported edit" "$output"
}

test_change_made_later_in_the_same_run_is_quiet() {
  new_workdir
  echo "set number" >"$work/repo/.vimrc"
  append="echo 'set mouse=a' >>'$work/home/.vimrc'"
  sync "$work/repo/.vimrc" "$work/home/.vimrc" "$append"

  output=$(sync "$work/repo/.vimrc" "$work/home/.vimrc" "$append")

  expect_quiet "private layer append" "$output"
}

test_dry_run_warns_without_recording() {
  new_workdir
  echo "set number" >"$work/repo/.vimrc"
  sync "$work/repo/.vimrc" "$work/home/.vimrc"
  echo "set mouse=a" >>"$work/home/.vimrc"
  dry=2 sync "$work/repo/.vimrc" "$work/home/.vimrc" >/dev/null

  # Had the dry run recorded the edited file, this real run would be quiet.
  output=$(sync "$work/repo/.vimrc" "$work/home/.vimrc")

  expect_warning "run after a dry run" "$output"
}

merge_direnv() {
  bash -c 'source "$1"; merge_direnv_config "$2" "$3"' merge "$lib" "$@"
}

expect_equal() {
  if [[ $2 != "$3" ]]; then
    echo "FAIL: $1: expected: $2, got: $3"
    failures=$((failures + 1))
  fi
}

test_direnv_merge_keeps_worktrees_trusted_on_this_machine() {
  new_workdir
  printf '[global]\nhide_env_diff = true\n\n[whitelist]\nprefix = ["~/code/app"]\n' >"$work/repo/direnv.toml"
  printf '[whitelist]\nexact = ["/code/other/.envrc"]\n' >"$work/home/direnv.toml"

  output=$(merge_direnv "$work/repo/direnv.toml" "$work/home/direnv.toml")

  expect_equal "direnv merge" '[global]
hide_env_diff = true

[whitelist]
exact = ["/code/other/.envrc"]
prefix = ["~/code/app"]' "$output"
}

test_direnv_merge_without_a_live_file_is_the_repo_file() {
  new_workdir
  printf '[whitelist]\nprefix = ["~/code/app"]\n' >"$work/repo/direnv.toml"

  output=$(merge_direnv "$work/repo/direnv.toml" "$work/home/direnv.toml")

  expect_equal "direnv merge on a fresh machine" '[whitelist]
prefix = ["~/code/app"]' "$output"
}

for test in $(declare -F | awk '$3 ~ /^test_/ { print $3 }'); do
  "$test"
  rm -rf "$work"
done

if [[ $failures -gt 0 ]]; then
  echo "$failures test(s) failed"
  exit 1
fi
echo "All drift tests passed"
