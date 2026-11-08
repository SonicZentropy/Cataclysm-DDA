---
name: cataclysm-sync
description: Sync upstream/master into the Cataclysm-BOYD fork and revert the commits the user names. Use when asked to sync/merge upstream, update the fork from CDDA upstream, or apply a list of reverts after an upstream merge.
user-invocable: true
---

# Cataclysm-BOYD upstream sync

Bring `upstream/master` (CleverRaven/Cataclysm-DDA) into this fork, revert exactly the
commits the user names, prove it still builds, and report. The deterministic half is a set
of `just` recipes in the repo (`.justfile` → `tools/sync.sh`, `tools/sync_check.py`); your
job is the judgment and the conversation.

This file lives in the repo on purpose (`.agents/skills/cataclysm-sync/`), so the workflow
is versioned with the game and discovered automatically when working in this checkout.

**The user chooses the reverts. You do not triage commits, do not propose candidates, and
do not revert anything they did not name.** Any problem you cannot settle mechanically —
a conflict, an ambiguous PR, a failing build you cannot fix — goes to the user as a
question, not a decision.

## Rules that are not negotiable

- Never `git push`. Never rebase. Never `git commit --amend` a merge.
- Work on the sync branch, never on `master`; `master` only moves when the user
  fast-forwards it themselves.
- C++17 only: never bump the standard, never introduce C++20/23 features.
- Never touch `.git/rr-cache`. If a cached rerere resolution re-introduces something the
  fork removed (the de-charge era did this), `git rerere forget <path>` for that path only.
- Do not run `just sync-build` more than you need to; it is a full MSVC build (tens of
  minutes). One clean build before the report is enough.
- Read `data/BOYD_CHANGES.md` and the `cataclysm` skill (§1b, §11) before judging a
  conflict; the fork's philosophy is written down there.

## The flow

### 1. Fetch and report the range

```sh
just sync-fetch
```

Prints `branch`, `base`, `upstream`, `commits`. Tell the user the range in one line (how
many commits, what the tip is) and whether it is worth proceeding. If `commits` is 0, stop:
nothing to do.

### 2. Branch and merge

```sh
just sync-start      # sync/upstream-YYYY-MM-DD, created or reused
just sync-merge      # git merge --no-edit upstream/master
```

`sync-start` refuses a dirty tracked tree; if that happens, tell the user what is
uncommitted rather than stashing it yourself.

### 3. Resolve the merge conflicts

Policy, in order:

1. Keep the fork's behaviour; take upstream's renames, refactors and file structure.
2. **Never silently accept an upstream refactor that deletes fork-adjacent code.** Stop and
   ask, with the file, the function or block, the line count, what upstream replaced it with,
   and what breaks if the fork side is dropped. Offer: keep the fork code / take upstream /
   stop the sync.
3. A cached `git rerere` resolution is a suggestion, not a decision — check it.
4. Reformat JSON you touch so it matches the surrounding file (2-space indent, spaced
   brackets). `tools/format/json_formatter.exe` exists if a file needs it.

Commit the merge when the tree is clean. Conflict resolutions that needed a judgment call
belong in the report.

### 4. Collect the revert list

The user may give it up front or after the merge. Accept PR numbers (`#88834`, `88834`), PR
URLs, or shas. Resolve each one:

```sh
just sync-find 88834
```

That prints `<sha> <date> <subject>` from `upstream/master`. Confirm anything surprising with
the user before reverting:

- a PR that resolves to **several** commits (a series): ask whether to revert all of them;
- a **merge commit** (reverting needs `-m` and a mainline): ask which mainline to use, or
  whether to skip it;
- no match: say so and ask for the sha.

### 5. Revert, oldest first

```sh
just sync-revert <sha>
```

Clean revert → a `git revert` commit, move on. On conflict the recipe aborts the revert,
leaves the tree clean, prints `REVERT CONFLICT: <sha>` and the conflicting paths, and exits
1. **That is a question for the user**, not something to solve quietly. Show the paths and
ask: resolve it by hand (and how), skip this revert, or stop the sync. Only hand-resolve a
revert when the user says how.

Record every outcome as you go: reverted (sha, PR, why), failed/skipped (sha, reason).

### 6. Check the tree

```sh
just sync-check
```

Verifies every changed JSON file parses, no conflict markers, no merge in progress, clean
tree. Fix what it reports (a stray comma from a conflict is the usual one) and re-run until
it prints `OK`.

### 7. Prove it builds — required

```sh
just sync-build
```

Full MSVC Release x64 build. This must pass **before** any report: the user asked for a
compiling tree, not a plausible one. If it fails, fix the cause when it is a mechanical
conflict artefact; if the fix is a design choice or touches fork behaviour, ask. Report the
build result either way, including the first error lines when it fails.

### 8. Write the report

Append a section to `UPSTREAM_SYNC_LOG.md` at the repo root (create it if missing), newest
first, after the `# Upstream sync log` heading:

```markdown
## <YYYY-MM-DD> — upstream <tip short> (<commits> commits)
Branch `<branch>` · <n> reverted · build: <ok|failed>

### Reverted
| commit | PR | why |
|---|---|---|

### Not reverted
| commit | PR | why |
|---|---|---|

### Merge decisions
- <file>: <what upstream did> → <what was kept, and who decided>

### Build
<ok, or the first error lines>
```

Then add one short line per revert to `data/BOYD_CHANGES.md` in the fork's voice with its
`PF` / `QOL` label, and commit both files as `Update changes`.

Finish by telling the user, in chat:

- what was merged (tip, count),
- what was reverted and what was not, with reasons,
- the build result,
- the fast-forward command: `git merge --ff-only <branch>`.

Do not push, do not merge into `master` yourself, and do not start another sync.

## When to stop and ask

Ask — do not decide — in every one of these cases:

- a conflict resolution would delete fork-adjacent code;
- a revert conflicts, or is empty, or resolves to several commits or a merge commit;
- `sync-check` reports something you cannot fix mechanically;
- the build fails in a way that needs a behavioural choice;
- the user's revert list names something that does not exist upstream.
