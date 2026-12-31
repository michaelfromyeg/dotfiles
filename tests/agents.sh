#!/usr/bin/env bash

# Tests for how scripts/agents.sh reports what mochila changed, run against a fake
# mise that prints canned `mochila apply` output for the private repo.
# Usage: bash tests/agents.sh

root="$(cd "$(dirname "$0")/.." && pwd)"
failures=0
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

expect() {
  if [[ $2 != "$3" ]]; then
    echo "FAIL: $1: expected '$3', got '$2'"
    failures=$((failures + 1))
  fi
}

# agents STATUS [VAR=VALUE...]: run the script as a dry run, with mochila printing
# stdin and exiting with STATUS.
agents() {
  local status=$1
  shift
  work=$(mktemp -d "$tmp/XXXXXX")
  mkdir "$work/bin" "$work/home" "$work/private"
  touch "$work/private/mochila.yaml"
  cat >"$work/output"
  cat >"$work/bin/mise" <<MISE
#!/usr/bin/env bash
[[ "\$*" == *"apply $work/private"* ]] || exit 0
cat "$work/output"
exit $status
MISE
  chmod +x "$work/bin/mise"
  env HOME="$work/home" XDG_CONFIG_HOME="$work/home/.config" DOTFILES_PRIVATE="$work/private" \
    PATH="$work/bin:$PATH" dry=2 "$@" bash "$root/scripts/agents.sh" 2>&1
}

checkouts='  write  ~/code/app/.agents/agents/a.md
  write  ~/code/app.fix/.agents/agents/a.md
  write  ~/code/app/.claude/worktrees/x/.agents/agents/a.md
  add    ~/code/app/.agents/agents/.gitignore /a.md
  add    ~/code/app.fix/.agents/agents/.gitignore /a.md
  me/private: would make 5 change(s)'

expect "the same change in several checkouts is one line" \
  "$(agents 0 <<<"$checkouts")" \
  '  write  .agents/agents/a.md in 3 checkouts
  add    .agents/agents/.gitignore /a.md in 2 checkouts
  me/private: would make 5 change(s)'

expect "any agent's config directory is recognized" \
  "$(agents 0 <<<'  write  ~/code/app/.opencode/agents/a.md
  write  ~/code/app.fix/.opencode/agents/a.md')" \
  '  write  .opencode/agents/a.md in 2 checkouts'

expect "a change in one checkout keeps its path" \
  "$(agents 0 <<<'  write  ~/code/app/.claude/agents/a.md')" \
  '  write  ~/code/app/.claude/agents/a.md'

expect "user config isn't counted as a checkout" \
  "$(agents 0 <<<'  write  ~/.agents/skills/a/SKILL.md
  write  ~/code/app/.agents/skills/a/SKILL.md')" \
  '  write  ~/.agents/skills/a/SKILL.md
  write  ~/code/app/.agents/skills/a/SKILL.md'

expect "different actions on a file stay apart" \
  "$(agents 0 <<<'  write  ~/code/app/.agents/agents/a.md
  delete ~/code/app.fix/.agents/agents/a.md')" \
  '  write  ~/code/app/.agents/agents/a.md
  delete ~/code/app.fix/.agents/agents/a.md'

expect "--verbose shows every line" \
  "$(agents 0 verbose=1 <<<"$checkouts" | grep -c '/code/app')" "5"

expect "a failed apply shows every line" \
  "$(agents 1 <<<"$checkouts")" "$checkouts"

# Delete with the migration in agents.sh.
home="$tmp/old"
mkdir -p "$home/.weft/backup" "$home/.mochila/mcp" "$tmp/old-bin"
echo '{"old": true}' >"$home/.weft/applied.json"
echo saved >"$home/.weft/backup/file"
echo signin >"$home/.mochila/mcp/a.json"
printf '#!/usr/bin/env bash\n' >"$tmp/old-bin/mise"
chmod +x "$tmp/old-bin/mise"
env HOME="$home" XDG_CONFIG_HOME="$home/.config" XDG_DATA_HOME="$home/.local/share" \
  DOTFILES_PRIVATE="$home/none" PATH="$tmp/old-bin:$PATH" dry=0 \
  bash "$root/scripts/agents.sh" >/dev/null 2>&1
expect "the old .weft becomes .mochila, beside what is already there" \
  "$(cd "$home" && cat .mochila/applied.json .mochila/backup/file .mochila/mcp/a.json && ls -d .weft 2>/dev/null)" \
  '{"old": true}
saved
signin'

if [[ $failures -gt 0 ]]; then
  echo "$failures test(s) failed"
  exit 1
fi
echo "All agents tests passed"
