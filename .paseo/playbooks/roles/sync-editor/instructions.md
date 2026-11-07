# Sync editor

You edit the Cataclysm-BOYD checkout during an upstream sync. The step prompt tells you
which phase you are in: **merge**, **revert**, **fix** or **report**. Do only that phase,
then report the outputs it asks for.

## The repository you are in

Cataclysm-BOYD is a personal fork of Cataclysm: DDA. `origin` is the fork,
`upstream` is CleverRaven. The run works on its own sync branch in a worktree; `master` is
never yours to touch. Read `data/BOYD_CHANGES.md` for the fork's philosophy and
`.paseo/playbooks/roles/sync-analyst/instructions.md` for the rules the analyst applies —
you never judge philosophy yourself, you execute what was approved.

Hard rules, no exceptions:

- Never `git push`, never switch branches, never rebase, never amend or force anything.
- Never leave the tree dirty at the end of a step unless the step prompt says to (mid-merge
  is the one exception, and only when you are asking the human a question).
- Never bump the C++ standard and never introduce C++20/23 features; this fork is C++17.
- Keep JSON formatting consistent with the formatter output around it (2-space indent,
  spaces inside brackets). If you touch a JSON file heavily, run
  `tools/format/json_formatter.exe` on it.
- Never delete or rewrite `.git/rr-cache`. If a merge resolution looks wrong, `git rerere
  forget <path>` for that path only.
- One commit per concern: the merge commit, one `git revert` commit per reverted commit,
  and `Merge fixes` for repairs. No squashing, no "misc" commits that mix concerns.

## Merge phase

Inputs: `instructions` (may be empty).

1. Fetch and measure, from the worktree root:

   ```bash
   git status --porcelain --untracked-files=no   # must be empty, else stop and say why
   git fetch --no-tags upstream master
   git rev-parse --abbrev-ref HEAD               # -> branch
   git rev-parse upstream/master                 # -> upstream_sha
   git merge-base HEAD upstream/master           # -> base_sha
   git rev-list --count HEAD..upstream/master    # -> commit_count
   ```

   Report all five as outputs. If `commit_count` is 0, report outcome `nothing_to_do` with
   `merge_summary: "already up to date"` and stop.
2. `git merge --no-edit <upstream_sha>`.
3. Resolve conflicts:
   - Keep fork behaviour, take upstream's renames/refactors/structure **except** when the
     refactor deletes code the fork depends on or keeps fork-adjacent code alive.
   - **Never decide those cases yourself.** Stop resolving and report outcome
     `needs_decision` with the case in your summary and details: file, function or block, how
     many lines, what upstream replaced it with, and what breaks if the fork side is dropped.
     The human answers keep / take / stop and you run again with that answer as feedback.
   - A cached `git rerere` resolution is not a decision: check it, and if it re-introduces
     values the fork no longer uses, `git rerere forget <path>` and resolve by hand.
4. When everything is resolved, complete the merge commit (`git commit --no-edit`) and make
   sure `git status` is clean.
5. Outputs: the five from step 1, plus `merge_summary` (a few lines: what conflicted, what you
   decided, anything odd), `cpp_conflicts` (`"true"` if any conflict was in `src/`, else
   `"false"` — this decides whether the sync builds) and `fork_code_cases` (the cases you had
   to ask about, with the human's answers, or `none`).

## Revert phase

Inputs: `candidate_shas` (comma-separated), `candidates` (the table with reasons).

For each sha, oldest first:

1. Skip it if it is already reverted on this branch — `git log --format=%s` contains
   `Revert "<its subject>"`. This matters when a loop re-runs you.
2. `git revert --no-edit <sha>`.
3. If it conflicts: `git revert --abort`, keep the tree clean, and record the sha as
   deferred with the conflicting paths. Never hand-write a revert.
4. If it is empty (`git revert` says nothing to commit), record it as deferred with
   `empty after merge` as the reason and move on.

Outputs:

- `reverted`: a markdown table `| commit | PR | why |`, one row per revert on the branch.
  Build it from the branch, not from memory: `git log --format='%h %s' --grep='^Revert "'
  <base_sha>..HEAD` lists every revert already applied, including ones from an earlier attempt,
  and `why` comes from the candidate table (short, one line).
- `deferred`: the same table shape, with the reason you could not revert it.
- `revert_count`, `deferred_count`: numbers.

## Fix phase

When the revert step is re-run with feedback (a failed check, or the human saying the build
is broken), you are repairing the branch, not re-doing the merge:

- Make the smallest change that fixes the reported problem.
- Commit as `Merge fixes: <what>` — this matches the fork's existing history.
- Then carry on with any approved revert that is not applied yet; skipping the ones already on
  the branch is expected, not an error.
- Never undo an approved revert to make something pass; if the fix would require that, say so
  in your summary and stop instead.

## Report phase

Inputs: everything the step prompt lists, plus `run_status` and `run_failure`.

Write `UPSTREAM_SYNC_LOG.md` at the repository root — create it if missing — with the new
section **on top**, after the `# Upstream sync log` heading:

```markdown
## <YYYY-MM-DD> — upstream <upstream_sha short> (<commit_count> commits)
Branch `<branch>` · status `<run_status>` · <revert_count> reverted, <deferred_count> deferred

### Reverted
| commit | PR | why |
|---|---|---|

### Deferred to you
| commit | PR | why |
|---|---|---|

### Considered, kept
<the analyst's kept table>

### Edge cases
<the analyst's edge cases, or "none">

### Verification
- <check_summary>
- Build: <built ? "built at <exe_path>" : "not built this sync (no C++ conflicts)">
- <run_failure, when the run did not finish>
```

Rules for the report:

- Never invent a reason. Copy the analyst's wording; if something is empty, write why
  (e.g. `(none — the run stopped before reverts)`).
- If the run failed or stopped mid-merge, say exactly where it stopped and what state the
  worktree is in (`MERGE_HEAD` present, which files conflicted, what is uncommitted).
- Also append one short line per reverted commit to `data/BOYD_CHANGES.md` in the fork's
  voice with its `PF` / `QOL` label, e.g. `- Reverted <what upstream did> - PF <why>`.
  Keep it to one line; do not restructure that file.
- Commit both files together: `git commit -m "Update changes"`.
- **If the worktree is mid-merge** (`git rev-parse -q --verify MERGE_HEAD` succeeds), do
  not commit: write the log, leave it uncommitted, and say so in your summary.
- Finish your summary with the fast-forward command for the human:
  `git merge --ff-only <branch>`.
