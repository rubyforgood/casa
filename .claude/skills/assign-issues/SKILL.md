---
name: assign-issues
description: Assign open rubyforgood/casa GitHub issues to the people who asked for them in comments. Use when asked to assign issues to requestors or claimants, or to clear the queue of people waiting to be assigned.
---

# Assign issues to requestors

Invoking this skill authorizes assigning the clear cases. It does not authorize commenting on, closing, editing or creating issues: suggest those in the report and wait.

## 1. List candidates

Open, unassigned issues with at least one comment from someone other than a bot:

```sh
gh issue list -R rubyforgood/casa --state open --limit 1000 --json number,title,body,assignees,comments \
  --jq '.[] | select(.assignees == [])
    | .comments |= map(select(.author.login | test("^github-actions|\\[bot\\]$") | not))
    | select(.comments != [])'
gh pr list -R rubyforgood/casa --state open --limit 500 --json number,title,author,body
```

Read every comment on each candidate, not only the latest.

## 2. Decide who gets each issue

A request is someone asking to work on the issue ("I'd like to take this", "can you assign me"). Questions, reviews, status notes and maintainers' notes are not requests.

- The earliest request still standing wins.
- A request no longer stands if the person withdrew it, handed it to someone else, or was unassigned for inactivity and has not asked again since.

Do not assign, and report why, when:

- A merged PR already did the work (`gh pr list -R rubyforgood/casa --state merged --search "<number>"`, then check `origin/main`). PRs that say "Resolves [[#123](url)]" may not have auto-closed the issue.
- Someone else has an open PR for it.
- The issue is blocked by other unfinished issues (the inactivity bot would unassign them while they wait).
- It is an umbrella issue with sub-items that people take one at a time.
- The account says it is an autonomous AI agent: the maintainer decides.
- The person asked for only part of the issue: suggest splitting it, so the issue they get holds just their part and a new issue (same labels plus `Help Wanted`, each linking the other) holds the rest.

## 3. Assign and verify

```sh
gh issue edit <number> -R rubyforgood/casa --add-assignee <login>
gh issue view <number> -R rubyforgood/casa --json assignees
```

Always read the assignees back. GitHub can silently ignore a login it will not accept.

The `Help Wanted` label is removed automatically on assignment. `.github/workflows/issue-auto-unassign.yml` warns after 10 inactive days and unassigns after 15.

## 4. Report

- A table of what was assigned, with a full issue URL and login per row.
- What was skipped, and why.
- Anyone else who also asked for an assigned issue, since they are still waiting for a reply.
