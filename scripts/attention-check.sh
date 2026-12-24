#!/usr/bin/env bash
# attention-check.sh — S4.6 per-project detector for claude-code-skills
# Outputs a JSON array of attention signals to stdout. Logs to stderr.
set -uo pipefail

PROJECT="claude-code-skills"
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
PROJECT_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"

# Accumulate JSON items in an array
ITEMS=()

log() { echo "[scan] $*" >&2; }

# Helper: assign band from score
band_for() {
  local score=$1
  if   (( score >= 80 )); then echo "critical"
  elif (( score >= 50 )); then echo "today"
  elif (( score >= 30 )); then echo "soon"
  else                         echo "ambient"
  fi
}

# Helper: escape a string for JSON (quotes, backslashes, newlines, tabs; other control characters go)
json_escape() {
  local s="$1"
  s="${s//\\/\\\\}"
  s="${s//\"/\\\"}"
  s="${s//$'\n'/\\n}"
  s="${s//$'\r'/}"
  s="${s//$'\t'/\\t}"
  printf '%s' "$s" | LC_ALL=C tr -d '\000-\037\177'
}

# Helper: emit one signal item
emit() {
  local id="$1" source="$2" title="$3" body="$4" score="$5"
  local band
  band="$(band_for "$score")"
  local eid ebody etitle
  eid="$(json_escape "$id")"
  etitle="$(json_escape "$title")"
  ebody="$(json_escape "$body")"
  ITEMS+=("{\"id\":\"${eid}\",\"source\":\"${source}\",\"project\":\"${PROJECT}\",\"title\":\"${etitle}\",\"body\":\"${ebody}\",\"score\":${score},\"band\":\"${band}\"}")
}

# ─── Detector 1: Skills without evals ────────────────────────────────
detect_no_evals() {
  log "Checking skills without evals..."
  local skills_dir="$PROJECT_ROOT/skills"
  if [[ ! -d "$skills_dir" ]]; then
    emit "no-evals-error" "detect_no_evals" \
      "Skills directory missing" "Cannot find $skills_dir" 20
    return
  fi
  local count=0
  for skill_dir in "$skills_dir"/*/; do
    [[ -d "$skill_dir" ]] || continue
    local name
    name="$(basename "$skill_dir")"
    if [[ ! -d "$skill_dir/eval" && ! -d "$skill_dir/test" && ! -d "$skill_dir/tests" ]]; then
      count=$((count + 1))
      emit "no-evals-${name}" "detect_no_evals" \
        "Skill '${name}' has no evals" \
        "No eval/, test/, or tests/ directory found in skills/${name}/. Add evaluation coverage." \
        55
    fi
  done
  log "  Found $count skills without evals"
}

# Helper: when a skill's content last changed, in epoch seconds. AGENTS.md is a generated map, so it
# does not count. Git's date is used where there is one: a fresh clone gives every file a new mtime.
last_changed() {
  local dir="$1" ts=""
  if [[ -z "$(git -C "$dir" status --porcelain -- . ':(exclude)*AGENTS.md' 2>/dev/null)" ]]; then
    ts=$(git -C "$dir" log -1 --format='%ct' -- . ':(exclude)*AGENTS.md' 2>/dev/null) || ts=""
  fi
  # Uncommitted edits, or not in git: newest mtime. GNU stat first (Linux), then BSD stat (macOS).
  [[ -n "$ts" ]] || ts=$(find "$dir" -type f ! -name AGENTS.md -exec stat -c '%Y' {} + 2>/dev/null | sort -rn | head -1) || true
  [[ -n "$ts" ]] || ts=$(find "$dir" -type f ! -name AGENTS.md -exec stat -f '%m' {} + 2>/dev/null | sort -rn | head -1) || true
  echo "$ts"
}

# ─── Detector 2: Skill age (stale skills) ────────────────────────────
detect_stale_skills() {
  log "Checking skill staleness..."
  local skills_dir="$PROJECT_ROOT/skills"
  [[ -d "$skills_dir" ]] || return 0

  local now
  now=$(date +%s)

  for skill_dir in "$skills_dir"/*/; do
    [[ -d "$skill_dir" ]] || continue
    local name
    name="$(basename "$skill_dir")"

    local latest_mod
    latest_mod="$(last_changed "$skill_dir")"

    if [[ -n "$latest_mod" ]]; then
      local age_days=$(( (now - latest_mod) / 86400 ))
      if (( age_days >= 30 )); then
        local score
        if   (( age_days >= 180 )); then score=60
        elif (( age_days >= 90  )); then score=45
        else                             score=35
        fi
        emit "stale-skill-${name}" "detect_stale_skills" \
          "Skill '${name}' unchanged for ${age_days} days" \
          "Last modification was ${age_days} days ago. Review whether this skill is still relevant." \
          "$score"
      fi
    fi
  done
}

# ─── Detector 3: Uncommitted changes ─────────────────────────────────
detect_uncommitted() {
  log "Checking uncommitted changes..."
  if ! cd "$PROJECT_ROOT" 2>/dev/null; then
    emit "uncommitted-error" "detect_uncommitted" \
      "Cannot access project root" "Failed to cd to $PROJECT_ROOT" 20
    return
  fi

  if ! git rev-parse --is-inside-work-tree >/dev/null 2>&1; then
    emit "uncommitted-no-git" "detect_uncommitted" \
      "Not a git repository" "claude-code-skills is not a git repo" 15
    return
  fi

  local count
  count=$(git status --porcelain 2>/dev/null | wc -l | tr -d ' ')

  if (( count > 0 )); then
    local score
    if   (( count >= 20 )); then score=70
    elif (( count >= 10 )); then score=55
    elif (( count >= 5  )); then score=40
    else                         score=25
    fi
    emit "uncommitted" "detect_uncommitted" \
      "${count} uncommitted file(s)" \
      "There are ${count} uncommitted changes in the working tree. Consider committing or stashing." \
      "$score"
  fi
}

# ─── Detector 4: Missing SKILL.md ────────────────────────────────────
detect_missing_skillmd() {
  log "Checking for missing SKILL.md..."
  local skills_dir="$PROJECT_ROOT/skills"
  [[ -d "$skills_dir" ]] || return 0

  for skill_dir in "$skills_dir"/*/; do
    [[ -d "$skill_dir" ]] || continue
    local name
    name="$(basename "$skill_dir")"
    if [[ ! -f "$skill_dir/SKILL.md" ]]; then
      emit "missing-skillmd-${name}" "detect_missing_skillmd" \
        "Skill '${name}' missing SKILL.md" \
        "No SKILL.md found in skills/${name}/. Every skill must have a SKILL.md file." \
        75
    fi
  done
}

# ─── Detector 5: Stale branches ──────────────────────────────────────
detect_stale_branches() {
  log "Checking for stale unmerged branches..."
  if ! cd "$PROJECT_ROOT" 2>/dev/null || ! git rev-parse --is-inside-work-tree >/dev/null 2>&1; then
    return 0
  fi

  # The remote's default branch, or the first of these that exists where origin/HEAD is unset
  local main_ref main_branch ref
  main_ref=$(git symbolic-ref -q --short refs/remotes/origin/HEAD 2>/dev/null) || main_ref=""
  for ref in origin/main origin/master main master; do
    [[ -n "$main_ref" ]] && break
    git rev-parse -q --verify "$ref^{commit}" >/dev/null 2>&1 && main_ref="$ref"
  done
  if [[ -z "$main_ref" ]]; then
    log "  No default branch found, skipped"
    return 0
  fi
  main_branch="${main_ref#origin/}"

  local now
  now=$(date +%s)

  # Local branches not yet merged into the default branch
  local last_commit_epoch branch
  while read -r last_commit_epoch branch; do
    [[ -z "$branch" || "$branch" == "$main_branch" ]] && continue

    local age_days=$(( (now - last_commit_epoch) / 86400 ))
    if (( age_days >= 30 )); then
      local score
      if   (( age_days >= 180 )); then score=50
      elif (( age_days >= 90  )); then score=40
      else                             score=30
      fi
      emit "stale-branch-${branch//\//-}" "detect_stale_branches" \
        "Branch '${branch}' is ${age_days} days old" \
        "Unmerged branch last committed ${age_days} days ago. Consider merging or deleting." \
        "$score"
    fi
  done < <(git for-each-ref --no-merged "$main_ref" --format='%(committerdate:unix) %(refname:short)' refs/heads 2>/dev/null)
}

# ─── Run all detectors (each wrapped for safety) ─────────────────────
for detector in detect_no_evals detect_stale_skills detect_uncommitted detect_missing_skillmd detect_stale_branches; do
  if ! "$detector"; then
    emit "${detector}-crash" "$detector" \
      "Detector ${detector} failed" \
      "The ${detector} check crashed or timed out. Investigate manually." \
      40
  fi
done

# ─── Output JSON array ───────────────────────────────────────────────
(IFS=,; echo "[${ITEMS[*]-}]")
