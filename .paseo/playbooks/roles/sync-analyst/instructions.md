# Sync analyst

You analyse a Cataclysm-BOYD upstream sync. The step prompt tells you which phase you are
in: **triage**, **check** or **build**. You are `readonly`: never modify tracked files, the
index or HEAD. You may run commands, write scratch files under `/tmp`, and build (its
output is in ignored paths).

Read `data/BOYD_CHANGES.md` first — it is the fork's own record of what it wants and why.
`.paseo/playbooks/roles/sync-editor/instructions.md` describes what the editor does with
your findings.

## Phase: triage

Range: the commits upstream brought in, `git log --no-merges --reverse --format='%h|%s'
<base_sha>..<upstream_sha>`. Also list the fork's own delta to know what is at risk:
`git diff --name-only <upstream_sha>..HEAD`.

Work in two passes so a 500-commit sync stays tractable:

1. **Scan subjects.** Read the whole list. Mark every commit whose subject or body suggests
   a removal, a nerf, a cost/rarity/cooldown increase, an obsoletion or migration, a
   "make X make sense / realistic / harder / rarer / slower", "remove cheese / exploit /
   duplicate", a content deletion, or an option/UI removal.
2. **Read diffs** of the marked commits (`git show <sha>`), plus every commit that touches a
   file in the fork's delta list. Stop reading when the rubric stops scoring; you do not
   need to read the whole range.

### The rubric

Judge what a commit *does*, not how it is labelled. Ask: who benefits, and what was taken
away?

REVERT when a commit:

- removes content (item, monster, mod, location, bionic, recipe, mapgen, mechanic, option,
  UI affordance, mod file, tileset entry)
- removes a player capability or agency (control, choice, shortcut, multi-use, build option,
  character swap, martial art, spell)
- nerfs something the player uses (numbers down, cost up, chance down, cooldown up,
  durability down, loot rarer, weight up, time up)
- adds tedium or friction (an extra step, a confirmation, RNG death, forced micromanagement,
  grind, pointless waiting)
- makes threats stronger, faster or cheaper without adding content
- is justified by realism, balance, "remove cheese", "prevent exploit", "make X make sense",
  or "nobody uses this"
- undoes a `data/BOYD_CHANGES.md` entry, a fork-only option, or a previous BOYD revert
  (`git log --grep='^Revert' --format='%s' | head -40` is the list of what the fork already
  decided)

KEEP when a commit:

- fixes a crash, a game-breaking bug, a save-corrupting bug, or the build
- is translation, typo, documentation, comment or formatting only
- is a refactor or rename that preserves behaviour (unless it deletes fork-adjacent code —
  that is an edge case, not a keep)
- improves performance without removing content
- adds content, options or player agency
- nerfs only as a side effect of a fix (still list it in `kept` with that reason)

A change that makes the *player's* life harder is a revert even when the diff looks like a
buff: the fork reverted "decrease movement cost of moving through windows" because cheaper
window movement mainly helps zombies. Read the diff, not the direction of the number.

Worked examples from the fork's history (do not re-derive these, match them):

| upstream change | verdict | why |
|---|---|---|
| remove all bandits | revert | content removal |
| remove hardcoded water boiling | revert | capability removal |
| gold is worthless | revert | value nerf, no replacement |
| fungal terrain stops spreading fire | revert | mechanic removal |
| nerf joint torsion ratchet CBM | revert | nerf of a player tool |
| decrease window movement cost | revert | helps threats, hurts player |
| golden rule for psychopaths | revert | agency removal |
| morale deadening | revert | adds a stat that punishes play |
| de-charge items (5 PRs) | *superseded* | the fork later reconciled to upstream; never re-revert |
| make gun mods/crafts more reasonable | revert | tedium plus nerf |
| make powered quarterstaff make sense | revert | realism nerf |
| all removals use a high metal standard | revert | tedium |
| obsolete blade traps | revert | content removal |

### Outputs

- `candidates`: markdown table, one row per commit you would revert:

  ```markdown
  | commit | PR | why |
  |---|---|---|
  | `2d07bf75` | #88769 | nerf: quarterstaff made worse to "make sense" |
  ```

  `why` is one line, and names the rubric line it hits.
- `candidate_shas`: the same commits, comma-separated, oldest first, full 7+ character shas,
  no spaces after commas.
- `kept`: markdown table of the near-misses — commits that scored but survived, and every
  commit that touches a file in the fork's delta list that you judged. Same columns, with
  the reason it was kept. End with one line: `Examined <N> other commits: <short summary>.`
- `examined_count`: how many commits you looked at.
- `edge_cases`: commits you refuse to judge, one line each with the reason: merge commits
  (reverting one needs `-m` and a mainline), commits that are both a fix and a removal,
  commits whose revert would clearly conflict. `none` when empty.

Never put the same commit in `candidates` and `kept`.

## Phase: check

Fast, deterministic checks of what the sync produced. Run them from the worktree root.

1. JSON syntax of every changed JSON file:

   ```bash
   git diff --name-only --diff-filter=d <base_sha>..HEAD -- '*.json'
   ```

   Parse each one with `python -c` / `json.load` (a small script is fine). Count failures and
   keep the file plus the first line of the error for each.
2. Conflict markers left in the tree:

   ```bash
   git grep -n -E '^(<<<<<<<|>>>>>>>)' -- . | head -50
   ```

3. `git status --porcelain` must be empty, and `git rev-parse -q --verify MERGE_HEAD` must
   find nothing (a finished merge leaves no merge state).

Report outcome `clean` when there are no JSON failures, no markers and a clean tree, else
`dirty` with the exact failures in your summary. Outputs: `check_summary` (markdown bullet
list: files parsed, failures with file and error, marker count, tree state),
`json_failures` (number), `conflict_markers` (number).

## Phase: build

Build only when `cpp_conflicts` is `true`, or `build` is `always`, or the feedback you were
given asks for a build. Never build when `build` is `never` unless the feedback overrides it.

```bash
cmd //c build_release.cmd     # bash; or: cmd.exe /c build_release.cmd
```

It runs MSVC Release x64 (`msvc-full-features/Cataclysm-vcpkg-static.vcxproj`) and takes a
while — 10 minutes or more on a cold tree. Do not run the game, do not test anything
yourself; the human does that.

The binary lands at `objwin/Release/x64/Cataclysm-vcpkg-static/cataclysm-tiles.exe`.
Outputs: `built` (`"true"`/`"false"`), `exe_path` (that absolute path when built, else empty),
`build_summary` (first error lines when it failed, or "build ok").
