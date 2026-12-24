#!/usr/bin/env bash
# Tests for attention-check.sh. Builds throwaway repositories, touches nothing else.
# Usage: bash scripts/test-attention-check.sh
set -uo pipefail
SRC="$(cd "$(dirname "$0")" && pwd)/attention-check.sh"
T="$(mktemp -d "${TMPDIR:-/tmp}/attention-check.XXXXXX")"
trap 'rm -rf "$T"' EXIT
FAILED=0
OLD="2020-01-01T00:00:00Z"

new_repo() { # <name> <default branch>: one old skill committed long ago
  R="$T/$1"; mkdir -p "$R/scripts" "$R/skills/old"
  cp "$SRC" "$R/scripts/"; echo x > "$R/skills/old/SKILL.md"; echo x > "$R/skills/old/AGENTS.md"
  git init -q "$R"; git -C "$R" symbolic-ref HEAD "refs/heads/$2"; commit "$OLD"
}
commit() { # <date>
  git -C "$R" add -A
  GIT_AUTHOR_DATE="$1" GIT_COMMITTER_DATE="$1" git -C "$R" -c user.name=t -c user.email=t@example.invalid \
    -c commit.gpgsign=false commit -q --allow-empty -m c
}
check() { # <label> <python expression over ids>
  if "${BASH:-bash}" "$R/scripts/attention-check.sh" 2>/dev/null | python3 -I -c '
import json, sys
ids = [i["id"] for i in json.load(sys.stdin)]
sys.exit(0 if eval(sys.argv[1]) else str(ids))' "$2"; then echo "PASS: $1"; else echo "FAIL: $1"; FAILED=1; fi
}

new_repo stale master
check "an old skill is stale in a fresh checkout" '"stale-skill-old" in ids'
echo y > "$R/skills/old/AGENTS.md"; commit "$(date -u +%Y-%m-%dT%H:%M:%SZ)"
check "a new AGENTS.md does not make the skill fresh" '"stale-skill-old" in ids'
echo y > "$R/skills/old/SKILL.md"
check "an uncommitted edit makes it fresh" '"stale-skill-old" not in ids and "uncommitted" in ids'

new_repo branches master
git -C "$R" checkout -q -b 'feat/a"b'; commit "$OLD"; git -C "$R" checkout -q master
check "a stale branch is found on master with no origin/HEAD, and its quote is escaped" "'stale-branch-feat-a\"b' in ids"
git -C "$R" checkout -q 'feat/a"b'
check "the default branch itself is never listed" '"stale-branch-master" not in ids'

new_repo noskills main
rm -rf "$R/skills"
check "a missing skills folder is one error, not a crash" '"no-evals-error" in ids and not [i for i in ids if i.endswith("-crash")]'
exit "$FAILED"
