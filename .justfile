# Build the release binary (runs vcvarsall then msbuild in one session)
build:
	./build_release.cmd

# --- upstream sync ---------------------------------------------------------
# The procedure lives in the cataclysm-sync skill; these recipes are the
# deterministic half so a sync is reproducible instead of remembered.

# Fetch upstream and print the merge range (branch, base, tip, commit count)
sync-fetch:
	./tools/sync.sh fetch

# Create or reuse today's sync branch (sync/upstream-YYYY-MM-DD) and switch to it
sync-start:
	./tools/sync.sh start

# Merge upstream/master into the current sync branch; conflicts stay in the tree
sync-merge:
	./tools/sync.sh merge

# Resolve a PR number (#88834 or 88834), a PR URL or a sha to upstream commits
sync-find ref:
	./tools/sync.sh find {{ref}}

# Revert one commit (add "1" as mainline for a merge commit); on conflict abort, exit 1
sync-revert sha mainline="":
	./tools/sync.sh revert {{sha}} {{mainline}}

# Deterministic checks: JSON syntax of changed files, conflict markers, tree state
sync-check base="":
	python tools/sync_check.py {{base}}

# Build the release binary; this must pass before the sync report is written
sync-build:
	./build_release.cmd
