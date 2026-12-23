#!/usr/bin/env bash

# Tests for bin/pr-feedback-guard, the hook that sends coding agents to
# gh pr-feedback. Each test gives it one shell command, as an agent would.
# Usage: bash tests/pr-feedback-guard.sh

# shellcheck disable=SC2016 # the commands under test are literal text

guard="$(cd "$(dirname "$0")/.." && pwd)/bin/pr-feedback-guard"
failures=0

data_home=$(mktemp -d)
trap 'rm -rf "$data_home"' EXIT
mkdir -p "$data_home/gh/extensions/gh-pr-feedback"

run_guard() {
  jq -n --arg command "$1" '{tool_name: "Bash", tool_input: {command: $command}}' |
    XDG_DATA_HOME="$data_home" "$guard" 2>&1
}

expect_blocked() {
  output=$(run_guard "$2")
  status=$?
  if [[ $status != 2 || $output != *"gh pr-feedback list"* ]]; then
    echo "FAIL: $1: expected a block that names gh pr-feedback, got exit $status: ${output:-<nothing>}"
    failures=$((failures + 1))
  fi
}

expect_allowed() {
  output=$(run_guard "$2")
  status=$?
  if [[ $status != 0 || -n $output ]]; then
    echo "FAIL: $1: expected it to go through quietly, got exit $status: $output"
    failures=$((failures + 1))
  fi
}

threads='query{repository(owner:"octo",name:"repo"){pullRequest(number:7){reviewThreads(last:60){nodes{id isResolved comments(first:4){nodes{body}}}}}}}'
resolve='mutation{resolveReviewThread(input:{threadId:"PRRT_1"}){clientMutationId}}'
reply='mutation{addPullRequestReviewThreadReply(input:{pullRequestReviewThreadId:"PRRT_1",body:"Done."}){clientMutationId}}'

expect_blocked "reading threads" "gh api graphql -f query='$threads' 2>/dev/null"
expect_blocked "a query over several lines" "gh api graphql -f query='query {
  repository(owner: \"octo\", name: \"repo\") { pullRequest(number: 7) {
    reviewThreads(first: 100) { nodes { id
      comments(first: 10) { nodes { body } } } } } } }'"
expect_blocked "a double-quoted query" 'gh api graphql -f query="query{repository(owner:\"octo\",name:\"repo\"){pullRequest(number:$n){reviewThreads(first:60){nodes{id comments(first:4){nodes{body}}}}}}}"'
expect_blocked "after cd" "cd /tmp/repo && gh api graphql -f query='$threads'"
expect_blocked "in a watch loop" "while true; do gh api graphql -f query='$threads'; sleep 60; done"
expect_blocked "in a command substitution" "threads=\"\$(gh api graphql -f query='$threads')\""
expect_blocked "with a variable set for it" "GH_PAGER=cat gh api graphql -f query='$threads'"
expect_blocked "resolving a thread" "gh api graphql -f query='$resolve'"
expect_blocked "replying to a thread" "gh api graphql -f query='$reply'"
expect_blocked "listing review comments over REST" "gh api repos/octo/repo/pulls/7/comments --paginate"
expect_blocked "listing reviews over REST" 'gh api "repos/{owner}/{repo}/pulls/$pr/reviews?per_page=100"'
expect_blocked "replying over REST" "gh api repos/octo/repo/pulls/7/comments/123/replies -f body=Done."

expect_allowed "gh pr-feedback itself" "gh pr-feedback list 7 --json"
expect_allowed "another API call" "gh api repos/octo/repo/pulls/7 --jq .head.sha"
expect_allowed "counting threads on several pull requests" "gh api graphql -f query='query{repository(owner:\"octo\",name:\"repo\"){a:pullRequest(number:7){reviewThreads(first:100){nodes{isResolved}}} b:pullRequest(number:8){reviewThreads(first:100){nodes{isResolved}}}}}'"
expect_allowed "counting threads, then reading comments another way" "gh api graphql -f query='query{repository(owner:\"octo\",name:\"repo\"){pullRequest(number:7){reviewThreads(first:100){nodes{isResolved}}}}}'; gh pr view 7 --json comments --jq '.comments[].body'"
expect_allowed "searching across pull requests" "gh api graphql -f query='query{search(query:\"is:pr\",type:ISSUE,first:50){nodes{... on PullRequest{reviewThreads(first:50){nodes{comments(first:1){nodes{body}}}}}}}}'"
expect_allowed "reopening a thread" "gh api graphql -f query='mutation{unresolveReviewThread(input:{threadId:\"PRRT_1\"}){clientMutationId}}'"
expect_allowed "submitting a review" "gh api repos/octo/repo/pulls/7/reviews -f event=COMMENT -f body=Hi"
expect_allowed "commenting on a line" "gh api --method POST repos/octo/repo/pulls/7/comments -f path=a.go -F line=3 -f body=Hi"
expect_allowed "searching code for a query" "rg 'gh api graphql.*reviewThreads.*comments' scripts"
expect_allowed "writing about one" "git commit -m 'Stop using gh api for reviewThreads and comments'"
expect_allowed "an explained exception" "gh api graphql -f query='$threads' # pr-feedback-guard: skip, need diffHunk"

rm -r "$data_home/gh/extensions/gh-pr-feedback"
expect_allowed "a machine without the extension" "gh api graphql -f query='$threads'"

if [[ $failures -gt 0 ]]; then
  echo "$failures test(s) failed"
  exit 1
fi
echo "All pr-feedback-guard tests passed"
