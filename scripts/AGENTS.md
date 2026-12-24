<!-- Parent: ../AGENTS.md -->
<!-- Generated: 2026-06-30 | Updated: 2026-09-27 -->

# scripts/

## Purpose

Holds `attention-check.sh`, this repo's per-project detector for the `~/projects` Attention Hub (header: "S4.6"). It is not part of CI. The Hub collector, `~/projects/scripts/attention-collect.sh`, runs it as `bash <repo>/scripts/attention-check.sh 2>/dev/null` from `~/projects` and merges the output into `wiki/attention/state.json`.

## Key Files

| File | Description |
|------|-------------|
| `attention-check.sh` | Bash scanner with five detectors (missing evals, stale skills, uncommitted changes, missing SKILL.md, stale unmerged branches); prints a JSON array of signals to stdout, `[scan]` logs to stderr |
| `test-attention-check.sh` | Runs the scanner against throwaway repositories: staleness, branches, JSON escaping, missing `skills/` |

## For AI Agents

### Working In This Directory

- External contract: the collector depends on this exact path, exit status 0, and a JSON array on stdout. A non-zero exit or invalid JSON becomes a critical `scanner_failed` item in the Hub. Do not rename or move the file, and never print anything but the array to stdout.
- Shebang is `#!/usr/bin/env bash`, but the script also runs under macOS `/bin/bash` 3.2 (verified 2026-09-27). Keep it that way — no `declare -A`, `mapfile`, `${var,,}`, or other Bash 4+ features.
- Keep `set -uo pipefail` without `-e`; detectors are meant to fail softly.
- The runner loop reports any detector returning non-zero as a crash (score 40). End every detector on a successful command or `return 0` — a bare `return` after a failed test counts as a crash.
- `emit` passes `id`, `title` and `body` through `json_escape`, so branch and skill names are safe in all three.
- `PROJECT_ROOT` is derived from the script's own location, so any cwd works.
- `PROJECT` is hard-coded at the top of the script and embedded in every signal — update it if the project is renamed.

### Testing Requirements

- `bash scripts/test-attention-check.sh` must pass; also run it once with `/bin/bash` to catch Bash 4-only syntax.
- To add a detector: define `detect_*`, emit only via `emit`, and append its name to the `for detector in …` loop at the bottom.

### Common Patterns

- Signal schema: `{id, source, project, title, body, score, band}`; `band` from `score`: ≥80 critical, ≥50 today, ≥30 soon, else ambient.
- Current scores: missing SKILL.md 75; no `eval/`/`test/`/`tests/` dir 55; stale skill 35/45/60 at 30/90/180 days since its content last changed; uncommitted files 25/40/55/70 at 1/5/10/20 files; stale branch 30/40/50; detector crash 40; setup errors 15–20. Nothing reaches 80, so this script never emits `critical` itself.
- No skill currently has an eval directory, so each run raises one `today` signal per skill until evals are added.
- Staleness is the last commit date of the skill's files other than `AGENTS.md` (newest mtime when there are uncommitted edits or no git), so a deepinit pass or a fresh clone does not reset it.
- Stale-branch detection compares with `origin/HEAD`, else the first of `origin/main`, `origin/master`, `main`, `master` that exists.

## Dependencies

### External

- Bash 3.2+, git, `find`, `date`, `stat` (GNU `-c '%Y'` tried first, then BSD `-f '%m'`)
- Consumer: `~/projects/scripts/attention-collect.sh` (outside this repo)

<!-- MANUAL: -->
