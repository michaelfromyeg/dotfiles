#!/usr/bin/env bash
# Inventory a repository's tooling signals for the agent-readiness skill.
# Prints what exists; judging it is the agent's job. Read-only.
# Usage: bash scan.sh [repo-dir]
# Runs under macOS /bin/bash 3.2: no mapfile, associative arrays or ${var,,},
# and no "${array[@]}" expansion of possibly-empty arrays under set -u.
set -uo pipefail

cd "${1:-.}" || exit 1

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
all="$tmp/all"   # every tracked (or unignored) file
code="$tmp/code" # minus fixtures, vendored and example code

broken_git=""
g() {
  if [ -n "$broken_git" ]; then
    git --git-dir=.git --work-tree=. "$@"
  else
    git "$@"
  fi
}

if git ls-files --cached --others --exclude-standard >"$all" 2>/dev/null; then
  :
elif [ -d .git ] && git --git-dir=.git --work-tree=. ls-files --cached --others --exclude-standard >"$all" 2>/dev/null; then
  broken_git=1
  echo "FINDING: git commands fail in this checkout (core.bare=$(git --git-dir=.git config --get core.bare 2>/dev/null || echo '?')); listed files with --git-dir/--work-tree"
else
  echo "FINDING: not a git work tree; listing files with find (ignores .gitignore)"
  find . \( -name .git -o -name node_modules -o -name .venv -o -name venv -o -name target \
    -o -name _build -o -name deps -o -name dist -o -name build -o -name .next -o -name .svelte-kit \
    -o -name __pycache__ -o -name .gradle -o -name .build -o -name Pods \) -prune -o -type f -print |
    sed 's|^\./||' >"$all"
fi

fixture_re='(^|/)(fixtures?|__fixtures__|testdata|test-data|vendor|third_party|examples?)/'
grep -vE "$fixture_re" "$all" >"$code"
# code shipped to hosts by config management is judged as payload, not as the repo's own project
repo_only="$tmp/repo_only"
grep -vE '(^|/)roles/[^/]+/files/' "$code" >"$repo_only"

section() { printf '\n## %s\n' "$1"; }
kv() { printf '%-28s %s\n' "$1:" "${2:--}"; }

# have <label> <path regex> [list]: matching paths, shallowest first, up to 5 plus a count of the rest
have() {
  local matches total shown
  matches=$(grep -E "$2" "${3:-$code}" | awk -F/ '{ print NF "\t" $0 }' | sort -n | cut -f2-)
  total=$(printf '%s' "$matches" | grep -c .)
  shown=$(printf '%s\n' "$matches" | head -5 | tr '\n' ' ')
  [ "$total" -gt 5 ] && shown="$shown(+$((total - 5)) more)"
  kv "$1" "$shown"
}

# grep_in <label> <path regex> <content regex>: distinct matches inside those files
grep_in() {
  kv "$1" "$(grep -E "$2" "$code" | tr '\n' '\0' |
    xargs -0 grep -ohE "$3" 2>/dev/null | sort -u | tr '\n' ' ')"
}

manifest_re='(^|/)(package\.json|pyproject\.toml|go\.mod|Cargo\.toml|mix\.exs|build\.gradle(\.kts)?|pom\.xml|Package\.swift)$'
# directory of each manifest; "." for the repo root
project_roots=$(grep -E "$manifest_re" "$repo_only" | sed -e 's|^[^/]*$|./&|' -e 's|/[^/]*$||' | sort -u)

section "Languages (file counts, excluding fixtures/vendor/examples)"
for lang in \
  'typescript/js|\.(ts|tsx|mts|cts|js|jsx|mjs|cjs)$' \
  'python|\.pyi?$' \
  'go|\.go$' \
  'rust|\.rs$' \
  'java|\.java$' \
  'kotlin|\.kt$' \
  'swift|\.swift$' \
  'elixir|\.exs?$' \
  'shell|\.(sh|bash|zsh)$' \
  'terraform|\.tf$' \
  'ansible (task/playbook files)|(^|/)(roles/[^/]+/tasks/[^/]+\.ya?ml|playbooks?/[^/]+\.ya?ml|ansible\.cfg)$'; do
  n=$(grep -cE "${lang#*|}" "$code")
  [ "$n" -gt 0 ] && kv "${lang%%|*}" "$n"
done
kv "excluded fixture/vendor files" "$(($(grep -c . "$all") - $(grep -c . "$code")))"
kv "deploy payload files" "$(($(grep -c . "$code") - $(grep -c . "$repo_only")))"

section "Projects"
kv "project roots (manifest dirs)" "$(printf '%s\n' "$project_roots" | head -10 | tr '\n' ' ')"
have "workspace config" '(^|/)(pnpm-workspace\.yaml|turbo\.json|nx\.json|go\.work|lerna\.json)$'
grep_in "Cargo/uv workspace table" '(^|/)(Cargo|pyproject)\.toml$' '^\[(workspace|tool\.uv\.workspace)\]'
printf 'deps installed (per root): '
for root in $project_roots; do
  present=""
  for d in node_modules .venv venv target _build deps .gradle .build; do
    [ -d "$root/$d" ] && present="$present$d,"
  done
  printf '%s=%s ' "$root" "${present:-none}"
done
printf '\n'

section "Manifests and lockfiles"
have "package.json" '(^|/)package\.json$' "$repo_only"
have "js lockfile" '(^|/)(pnpm-lock\.yaml|package-lock\.json|yarn\.lock|bun\.lockb?)$'
have "pyproject.toml" '(^|/)pyproject\.toml$' "$repo_only"
have "python legacy" '(^|/)(setup\.py|setup\.cfg|[^/]*requirements[^/]*\.txt|Pipfile|poetry\.lock)$' "$repo_only"
have "deploy payload manifests" '(^|/)roles/[^/]+/files/.*(requirements[^/]*\.txt|package\.json|pyproject\.toml)$'
have "uv.lock / script locks" '(^|/)uv\.lock$|\.py\.lock$'
pep723=$(grep -E '\.py$' "$code" | tr '\n' '\0' | xargs -0 grep -lE '^# /// script' 2>/dev/null | grep -c .)
[ "$pep723" -gt 0 ] && kv "PEP 723 scripts" "$pep723 ($(grep -E '\.py$' "$code" | tr '\n' '\0' | xargs -0 grep -ohE '^# requires-python = "[^"]*"' 2>/dev/null | sort -u | sed 's/^# //' | tr '\n' ' '))"
have "go.mod / go.sum" '(^|/)go\.(mod|sum|work)$'
have "Cargo.toml / lock" '(^|/)Cargo\.(toml|lock)$'
have "gradle" '(^|/)(build|settings)\.gradle(\.kts)?$|(^|/)gradlew$|libs\.versions\.toml$'
have "maven" '(^|/)(pom\.xml|mvnw)$'
have "swift" '(^|/)Package\.(swift|resolved)$|\.xcodeproj/project\.pbxproj$|(^|/)(project\.yml|Project\.swift)$'
have "mix.exs / mix.lock" '(^|/)mix\.(exs|lock)$'
have "ansible collections" '(^|/)(collections/)?requirements\.ya?ml$|(^|/)galaxy\.ya?ml$'

section "Toolchain pins"
have "version files" '(^|/)(\.tool-versions|\.?mise\.toml|\.nvmrc|\.node-version|\.python-version|\.swift-version|rust-toolchain(\.toml)?|\.java-version|\.sdkmanrc)$'
ignored_pins=""
for f in .tool-versions mise.toml .mise.toml .nvmrc .node-version .python-version rust-toolchain.toml; do
  g check-ignore -q "$f" 2>/dev/null && ignored_pins="$ignored_pins$f "
done
kv "pin files gitignored" "$ignored_pins"
for root in $project_roots; do
  if [ -f "$root/package.json" ] && command -v jq >/dev/null 2>&1; then
    kv "$root packageManager/engines" "$(jq -c '{packageManager, engines} | with_entries(select(.value != null))' "$root/package.json" 2>/dev/null)"
  fi
done
grep_in "go toolchain/tools" '(^|/)go\.mod$' '^(go|toolchain|tool) .*'
grep_in "requires-python" '(^|/)pyproject\.toml$' 'requires-python *= *"[^"]*"'
grep_in "rust edition/version" '(^|/)Cargo\.toml$' '^(edition|rust-version) *= *"[^"]*"'

section "Task runner (repo root and project roots)"
have "runner files" '(^|/)(justfile|Justfile|\.justfile|Makefile|Taskfile\.ya?ml)$'
recipe_re='^(check|test|fix|lint|format|fmt|typecheck|ci|setup)'
for root in . $project_roots; do
  for f in "$root/justfile" "$root/Justfile" "$root/Makefile"; do
    [ -f "$f" ] || continue
    printf '%s targets: %s\n' "$f" "$(grep -oE '^[a-zA-Z0-9_-][a-zA-Z0-9_.-]*( [^:=]*)?:' "$f" | grep -v ':=' | sed 's/[ :].*//' | sort -u | tr '\n' ' ')"
    printf '%s key recipes:\n' "$f"
    awk -v re="$recipe_re" '
      $0 ~ re "[a-zA-Z0-9_-]*( [^:=]*)?:([^=]|$)" { p = 1; print "  " $0; next }
      p && /^[ \t]+[^ \t]/ { print "  " $0; next }
      { p = 0 }' "$f" | head -40
  done
  if [ -f "$root/package.json" ] && command -v jq >/dev/null 2>&1; then
    printf '%s/package.json scripts:\n' "$root"
    jq -r '.scripts // {} | to_entries[] | "  \(.key): \(.value)"' "$root/package.json"
  fi
done | awk '!seen[$0]++'

section "Tool configs"
have "oxc" '(^|/)(\.oxlintrc\.json|oxlint\.config\.[cm]?[jt]s|\.oxfmtrc\.jsonc?|oxfmt\.config\.[cm]?[jt]s)$'
have "eslint/prettier/biome" '(^|/)(\.?eslint[^/]*|\.prettierrc[^/]*|prettier\.config\.[^/]*|biome\.jsonc?)$'
have "tsconfig" '(^|/)tsconfig[^/]*\.json$'
have "knip/depcruise/madge" '(^|/)(knip\.jsonc?|\.knip\.jsonc?|knip\.config\.[jt]s|\.dependency-cruiser\.[^/]*|\.madgerc)$'
have "vitest/jest/playwright" '(^|/)(vitest|jest|playwright)\.config\.[^/]*$'
grep_in "js dev tools" '(^|/)package\.json$' '"(oxlint|oxlint-tsgolint|oxfmt|eslint|prettier|@biomejs/biome|typescript|knip|madge|dpdm|dependency-cruiser|vitest|jest|@playwright/test|husky|lefthook|lint-staged|simple-git-hooks|syncpack|turbo|nx|size-limit|@changesets/cli|fast-check|@fast-check/vitest|@stryker-mutator/core|ts-morph|jscodeshift)"'
grep_in "pyproject [tool.*]" '(^|/)pyproject\.toml$' '^\[tool\.[a-z_-]+'
grep_in "python dev tools" '(^|/)pyproject\.toml$' '"(ruff|ty|mypy|pyright|basedpyright|pytest|pytest-xdist|pytest-randomly|pytest-cov|vulture|deadcode|deptry|tach|import-linter|pip-audit|black|isort|flake8|pylint|hypothesis|syrupy|inline-snapshot|mutmut|atheris|libcst)[^a-z_-]'
have "python tool files" '(^|/)(ruff\.toml|\.ruff\.toml|ty\.toml|mypy\.ini|\.mypy\.ini|pyrightconfig\.json|tach\.toml|\.importlinter|\.flake8|pytest\.ini|tox\.ini|noxfile\.py)$'
have "verification" '(^|/)(sgconfig\.ya?ml|fuzz/Cargo\.toml|\.cargo/mutants\.toml|stryker\.conf[^/]*|[^/]*\.tla|evals?/[^/]+)$'
have "snapshots" '(^|/)(__snapshots__|snapshots|testdata/fuzz)/[^/]+$'
have "golangci" '(^|/)\.golangci\.(ya?ml|toml|json)$'
grep_in "cargo lints" '(^|/)Cargo\.toml$' '^\[(workspace\.)?lints[^]]*\]'
have "rust tool files" '(^|/)(deny\.toml|clippy\.toml|\.clippy\.toml|rustfmt\.toml|\.rustfmt\.toml|\.config/nextest\.toml)$'
grep_in "gradle plugins" '(^|/)(build\.gradle(\.kts)?|libs\.versions\.toml)$' '(spotless|detekt|ktlint|ktfmt|errorprone|nullaway|kover|jacoco|com\.autonomousapps|archunit|konsist|dependency-check)'
have "jvm tool files" '(^|/)(detekt[^/]*\.ya?ml|checkstyle[^/]*\.xml|qodana\.ya?ml)$'
have "swift tool files" '(^|/)(\.swiftlint\.ya?ml|\.swift-format|\.swiftformat|\.periphery\.ya?ml)$'
grep_in "mix deps" '(^|/)mix\.exs$' '\{:(credo|dialyxir|sobelow|mix_audit|excoveralls|boundary|mix_unused|styler),'
have "elixir tool files" '(^|/)(\.credo\.exs|\.formatter\.exs|\.dialyzer_ignore\.exs|\.sobelow-conf)$'
have "shell tool files" '(^|/)\.shellcheckrc$|\.bats$'
have "infra configs" '(^|/)(ansible\.cfg|\.ansible-lint|\.terraform\.lock\.hcl|Chart\.yaml|kustomization\.ya?ml|\.sops\.yaml|molecule/.+\.ya?ml)$'
have "other linters" '(^|/)(\.hadolint\.ya?ml|\.tflint\.hcl|_typos\.toml|typos\.toml|\.typos\.toml|\.markdownlint[^/]*|\.yamllint[^/]*|\.gitleaks\.toml|\.trivyignore|zizmor\.ya?ml|\.github/actionlint\.ya?ml)$'

section "CI"
have "github workflows" '^\.github/workflows/[^/]+\.ya?ml$' "$all"
have "local actions" '^\.github/actions/.+/action\.ya?ml$' "$all"
have "other CI" '^(\.gitlab-ci\.yml|\.circleci/config\.yml|\.buildkite/[^/]+|Jenkinsfile|azure-pipelines\.yml|bitbucket-pipelines\.yml)$' "$all"
on_pr=0
on_push=0
touch "$tmp/pr_workflows" "$tmp/other_workflows"
grep -E '^\.github/workflows/[^/]+\.ya?ml$' "$all" >"$tmp/workflows"
while read -r wf; do
  # keys of the top-level `on:` block only (job names like `release:` and permission keys are not triggers)
  triggers=$(awk '
    /^("?on"?|true):/ {
      rest = $0; sub(/^[^:]*:[ \t]*/, "", rest)
      sub(/[ \t]*#.*/, "", rest)
      if (rest != "") { gsub(/[][",]/, " ", rest); print rest; exit }
      inon = 1; next
    }
    inon && /^[^ \t#]/ { exit }
    inon { sub(/[ \t]+#.*/, "") }
    inon && keyind == 0 && /^[ \t]+- / { k = $0; sub(/^[ \t]+- */, "", k); print k; next }
    inon && /^[ \t]+[a-z_]+:/ {
      match($0, /^[ \t]*/)
      if (keyind == 0) keyind = RLENGTH
      if (RLENGTH == keyind) { k = $0; sub(/^[ \t]*/, "", k); sub(/:.*/, "", k); print k }
    }' "$wf" | tr '\n' ' ' | tr -s ' ')
  case " $triggers " in
    *" pull_request "* | *" pull_request_target "*)
      on_pr=$((on_pr + 1))
      echo "$wf" >>"$tmp/pr_workflows"
      ;;
    *) echo "$wf" >>"$tmp/other_workflows" ;;
  esac
  case " $triggers " in *" push "*) on_push=$((on_push + 1)) ;; esac
  # jobs are keys at the first indentation under `jobs:`; job-level timeout-minutes sits one level deeper
  jobs_timeouts=$(awk '
    /^jobs:/ { injobs = 1; next }
    injobs && /^[^ \t#]/ { injobs = 0 }
    injobs && /^[ \t]+[A-Za-z0-9_-]+:[ \t]*$/ {
      match($0, /^[ \t]*/)
      if (jobind == 0) jobind = RLENGTH
      if (RLENGTH == jobind) jobs++
    }
    injobs && /^[ \t]+timeout-minutes:/ { match($0, /^[ \t]*/); if (RLENGTH == jobind * 2) t++ }
    END { print t + 0 "/" jobs + 0 }' "$wf")
  top_perms=no
  grep -qE '^permissions:' "$wf" && top_perms=yes
  top_conc=no
  grep -qE '^concurrency:' "$wf" && top_conc=yes
  printf '%s\n  triggers: %s\n  top-level permissions: %s  top-level concurrency: %s  jobs with timeout-minutes: %s  job-level permissions blocks: %s\n' \
    "$wf" "${triggers:--}" "$top_perms" "$top_conc" "$jobs_timeouts" "$(grep -cE '^[ \t]{4}permissions:' "$wf")"
done <"$tmp/workflows"
kv "workflows on PR / on push" "$on_pr / $on_push"
printf 'risky CI patterns (file:line):\n'
grep -E '^\.github/(workflows/[^/]+|actions/.+/action)\.ya?ml$' "$all" | tr '\n' '\0' |
  xargs -0 grep -nE 'pull_request_target|workflow_run|runs-on:.*self-hosted|refs/pull/|head\.sha|head\.ref|github\.event\.(pull_request|issue|comment|review)[^ }]*\.(title|body|head_ref|label)|\$\{\{ *inputs\.' 2>/dev/null | head -20
uses_list=$(grep -E '^\.github/(workflows/[^/]+|actions/.+/action)\.ya?ml$' "$all" | tr '\n' '\0' |
  xargs -0 grep -hoE 'uses:[[:space:]]*[^[:space:]#]+' 2>/dev/null | sed 's/uses:[[:space:]]*//')
if [ -n "$uses_list" ]; then
  first=$(printf '%s\n' "$uses_list" | grep -E '^(actions|github)/')
  third=$(printf '%s\n' "$uses_list" | grep -vE '^(actions|github)/|^\./|^docker://')
  kv "action pins (SHA/total)" "first-party $(printf '%s' "$first" | grep -cE '@[0-9a-f]{40}')/$(printf '%s' "$first" | grep -c .), third-party $(printf '%s' "$third" | grep -cE '@[0-9a-f]{40}')/$(printf '%s' "$third" | grep -c .), local $(printf '%s\n' "$uses_list" | grep -c '^\./')"
  kv "third-party actions" "$(printf '%s\n' "$third" | sed 's/@.*//' | sort -u | tr '\n' ' ')"
fi
printf 'CI commands (PR workflows first; run/script blocks and uses:, first 100 lines):\n'
# shellcheck disable=SC2016 # awk program, not shell expansion
{
  cat "$tmp/pr_workflows"
  grep -E '^\.github/actions/.+/action\.ya?ml$|^\.gitlab-ci\.yml$|^\.circleci/config\.yml$' "$all"
  cat "$tmp/other_workflows"
} | tr '\n' '\0' |
  xargs -0 awk '
    FNR == 1 { inblock = 0 }
    {
      match($0, /^[ ]*/)
      indent = RLENGTH
      if (inblock && $0 !~ /^[ ]*$/ && indent <= blockindent) inblock = 0
      if (inblock) { print FILENAME ":" FNR ":" $0; next }
      if ($0 ~ /^[ ]*(- )?(run|script|before_script):/ || $0 ~ /^[ ]*(- )?uses:/) {
        print FILENAME ":" FNR ":" $0
        if ($0 ~ /(run|script|before_script):[ ]*([|>][-+]?)?[ ]*$/) { inblock = 1; blockindent = indent }
      }
    }' 2>/dev/null | grep -vE ':[0-9]+:[[:space:]]*(echo|printf) ' | head -100

section "Git hooks"
have "repo hook config" '(^|/)(\.pre-commit-config\.ya?ml|prek\.toml|\.?lefthook\.ya?ml|\.husky/[^/]+|\.lintstagedrc[^/]*|\.githooks/[^/]+)$' "$all"
grep_in "hooks in package.json" '(^|/)package\.json$' '"(simple-git-hooks|lint-staged|husky)"'
repo_hooks_dir=$(g rev-parse --git-path hooks 2>/dev/null)
kv "installed in .git/hooks" "$(find "${repo_hooks_dir:-/nonexistent}" -maxdepth 1 -type f ! -name '*.sample' 2>/dev/null | sed 's|.*/||' | tr '\n' ' ')"
hooks_scope=$(g config --show-scope --get core.hooksPath 2>/dev/null)
if [ -n "$hooks_scope" ]; then
  scope=${hooks_scope%%[[:space:]]*}
  hooks_dir=$(printf '%s' "$hooks_scope" | sed 's/^[a-z]*[[:space:]]*//; s|^~|'"$HOME"'|')
  kv "core.hooksPath ($scope)" "$hooks_dir (overrides .git/hooks)"
  kv "hooks there" "$(find "$hooks_dir" -maxdepth 1 -type f ! -name '*.sample' 2>/dev/null | sed 's|.*/||' | tr '\n' ' ')"
  if [ "$scope" = global ] || [ "$scope" = system ]; then
    kv "global hooks call repo hooks" "$(cat "$hooks_dir"/* 2>/dev/null | grep -oE 'pre-commit-config|prek|lefthook|husky|simple-git-hooks|git-path hooks|\.git/hooks' | sort -u | tr '\n' ' ')"
  fi
fi

section "Secrets (counts only; values never printed)"
have "risky tracked files" '(^|/)(\.env(\.[a-z]+)?|[^/]*\.local\.[a-z]+|id_(rsa|ed25519|ecdsa)|[^/]*\.(pem|p12|pfx|key|keystore|jks)|\.npmrc|\.pypirc|credentials(\.json)?)$|(^|/)\.claude/settings\.local\.json$' "$all"
# shellcheck disable=SC2016 # literal $ANSIBLE_VAULT header
tr '\n' '\0' <"$all" | xargs -0 grep -lE '^\$ANSIBLE_VAULT;|^sops:|"sops": *\{|^-----BEGIN PGP MESSAGE' 2>/dev/null >"$tmp/encrypted"
have "encrypted files (vault/sops)" '.' "$tmp/encrypted"
secret_re='-----BEGIN [A-Z ]*PRIVATE KEY-----|AKIA[0-9A-Z]{16}|gh[pousr]_[A-Za-z0-9]{36}|github_pat_[A-Za-z0-9_]{40,}|sk-[A-Za-z0-9_-]{20,}|xox[abprs]-[A-Za-z0-9-]{10,}|(api[_-]?key|auth[_-]?token|access[_-]?token|client[_-]?secret|secret[_-]?key|password|passwd)["'"'"']?[[:space:]]*[:=][[:space:]]*["'"'"']?[A-Za-z0-9_./+-]{16,}'
kv "pattern hits (file: lines)" "$(grep -vxF -f "$tmp/encrypted" "$all" |
  grep -vE '(^|/)(pnpm-lock\.yaml|package-lock\.json|yarn\.lock|uv\.lock|Cargo\.lock|go\.sum|poetry\.lock|mix\.lock)$|\.(svg|png|jpe?g|gif|ico|woff2?)$' | tr '\n' '\0' |
  xargs -0 grep -IicE -e "$secret_re" 2>/dev/null | grep -v ':0$' | head -10 | tr '\n' ' ')"
if command -v gitleaks >/dev/null 2>&1; then
  kv "gitleaks (history)" "$(gitleaks git --redact --no-banner . 2>&1 | grep -oE '(no leaks found|leaks found: [0-9]+)' | tail -1)"
else
  kv "gitleaks (history)" "not installed"
fi

section "Repo files"
have "README" '^README(\.[a-z]+)?$' "$all"
have "LICENSE" '^(LICEN[CS]E|COPYING)(\.[a-z]+)?$' "$all"
have "AGENTS.md" '(^|/)AGENTS\.md$' "$all"
have "CLAUDE.md" '(^|/)CLAUDE\.md$' "$all"
[ -L CLAUDE.md ] && kv "CLAUDE.md symlink ->" "$(readlink CLAUDE.md)"
have "agent config" '^\.(claude|agents|codex|cursor)/[^/]+$|^\.claude/hooks/' "$all"
have "SKILL.md files" '(^|/)SKILL\.md$' "$all"
have "CODEOWNERS" '^(\.github/|docs/)?CODEOWNERS$' "$all"
have "SECURITY/CONTRIBUTING" '^(\.github/)?(SECURITY|CONTRIBUTING)\.md$' "$all"
have "CHANGELOG" '^CHANGELOG(\.md)?$' "$all"
have ".gitignore" '^\.gitignore$' "$all"
have "editor/git attributes" '^(\.editorconfig|\.gitattributes|\.git-blame-ignore-revs)$' "$all"
have "PR/issue templates" '^\.github/(pull_request_template\.md|PULL_REQUEST_TEMPLATE/|ISSUE_TEMPLATE/)' "$all"
have "dependency bot" '^(renovate\.json5?|\.renovaterc(\.json)?|\.github/renovate\.json5?|\.github/dependabot\.ya?ml)$' "$all"
have "env template" '(^|/)\.env\.(example|sample|template|dist)$|(^|/)env\.example$' "$all"
have "devcontainer" '^\.devcontainer/' "$all"
have "docker" '(^|/)(Dockerfile[^/]*|\.dockerignore|(docker-)?compose[^/]*\.ya?ml)$'
have "docs" '^docs/' "$all"

section "Size hotspots (excluding lockfiles, snapshots, fixtures, encrypted files)"
hot="$tmp/hot"
grep -vxF -f "$tmp/encrypted" "$code" |
  grep -vE '(^|/)(pnpm-lock\.yaml|package-lock\.json|yarn\.lock|uv\.lock|Cargo\.lock|go\.sum|poetry\.lock|mix\.lock|Package\.resolved)$|\.(snap|min\.js|map)$|(^|/)__snapshots__/' >"$hot"
if [ -s "$hot" ]; then
  printf 'largest files (KB):\n'
  tr '\n' '\0' <"$hot" | xargs -0 du -k 2>/dev/null | sort -rn | head -5
  printf 'longest source files (lines):\n'
  grep -E '\.(ts|tsx|js|jsx|py|go|rs|java|kt|swift|ex|exs|sh)$' "$hot" | tr '\n' '\0' |
    xargs -0 wc -l 2>/dev/null | grep -vE ' total$|^ *0$' | sort -rn | head -5
fi

section "GitHub (read-only)"
if command -v gh >/dev/null 2>&1 && gh repo view >/dev/null 2>&1; then
  gh repo view --json nameWithOwner,visibility,defaultBranchRef,deleteBranchOnMerge,mergeCommitAllowed,squashMergeAllowed,rebaseMergeAllowed \
    --jq '"repo: \(.nameWithOwner)  visibility: \(.visibility)  default: \(.defaultBranchRef.name)\ndelete-branch-on-merge: \(.deleteBranchOnMerge)  merge/squash/rebase allowed: \(.mergeCommitAllowed)/\(.squashMergeAllowed)/\(.rebaseMergeAllowed)"'
  branch=$(gh repo view --json defaultBranchRef --jq .defaultBranchRef.name)
  kv "classic protection" "$(gh api "repos/{owner}/{repo}/branches/$branch" \
    --jq '"protected=\(.protected) required checks=\(.protection.required_status_checks.contexts // [] | join(","))"' 2>/dev/null || echo unknown)"
  if rules=$(gh api "repos/{owner}/{repo}/rules/branches/$branch" \
    --jq '[.[] | if .type == "required_status_checks" then "required_status_checks(\(.parameters.required_status_checks | map(.context) | join(",")))" else .type end] | unique | join(" ")' 2>&1); then
    rules=${rules:-none}
  else
    case "$rules" in
      *"Upgrade to GitHub Pro"* | *"not available"*)
        rules="unavailable: private repo on a plan without rulesets/protection (nothing can be enforced)"
        ;;
      *) rules="unknown ($(printf '%s' "$rules" | grep -oE 'HTTP [0-9]+' | head -1))" ;;
    esac
  fi
  kv "ruleset rules" "$rules"
  kv "security_and_analysis" "$(gh api "repos/{owner}/{repo}" --jq '.security_and_analysis // "not visible (needs admin)" | if type == "object" then with_entries(.value = .value.status) else . end | tostring' 2>/dev/null || echo unknown)"
  printf 'open PRs:\n'
  gh pr list --state open --limit 10 --json number,title,headRefName --jq '.[] | "  #\(.number) \(.title) [\(.headRefName)]"' 2>/dev/null
  printf 'recent CI runs (last 50, by workflow):\n'
  gh run list --limit 50 --json workflowName,conclusion,event \
    --jq 'group_by(.workflowName)[] | "  \(.[0].workflowName): \(map(select(.conclusion == "failure")) | length) failed of \(length) (events: \(map(.event) | unique | join(",")))"' 2>/dev/null
else
  echo "gh unavailable or not a GitHub repo"
fi
