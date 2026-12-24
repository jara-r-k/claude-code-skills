<!-- Parent: ../AGENTS.md -->
<!-- Generated: 2026-06-30 | Updated: 2026-09-27 -->

# skills/gmail-workflow/

## Purpose

Companion skill for the Gmail MCP server with four workflows: drafting (always saved as drafts, never sent), inbox triage into four urgency groups, search with Gmail operators, and draft listing/revision. Read, search, and draft only — it never sends, modifies, or deletes mail.

## Key Files

| File | Description |
|------|-------------|
| `SKILL.md` | Seven-tool Gmail MCP catalogue, four workflows, error table (MCP disconnected, rate limits, no results, auth failure), three examples, `## Important` rules. `mcp-server: gmail`, ~760 words |

## For AI Agents

### Working In This Directory

- Hard rule: never send email. Every compose or reply goes through `gmail_create_draft`, and the full draft (To, Subject, Body) is shown to the user.
- Call `gmail_get_profile` at session start to confirm the active account.
- No update or delete tool is catalogued: a revision is a new draft and the old one stays. The skill must say so rather than imply otherwise.
- `gmail_list_labels` is catalogued but unused by any workflow.

### Testing Requirements

- Run the local CI command from the root `AGENTS.md` and `/skill-compliance-checklist skills/gmail-workflow/SKILL.md`.
- Manual, against a live Gmail MCP: drafts are saved and never sent, triage yields the four groups, searches build valid operator queries.

### Common Patterns

- Search operators: `from:`, `to:`, `subject:`, `has:attachment`, `after:`, `before:`, `is:unread`.
- Triage groups: Urgent, Action required, Informational, Low priority.
- Privacy: do not log, store, or summarise email content beyond the current session.

## Dependencies

### External

- Gmail MCP server with valid OAuth credentials (tool names follow the `gmail_*` convention above)

<!-- MANUAL: -->
