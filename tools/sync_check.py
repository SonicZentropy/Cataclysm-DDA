#!/usr/bin/env python3
"""Deterministic checks for an upstream sync branch.

Cheap things that must be true before a sync report is worth writing:

  * every JSON file the sync touched still parses
  * no conflict markers were left in the tree
  * the working tree is clean and no merge is still in progress

Usage:
    python tools/sync_check.py [base]

`base` defaults to the merge-base with upstream/master, i.e. the upstream commit the
branch was last synced to. Exits 0 when everything is fine, 1 otherwise, and prints one
line per problem.
"""

import json
import os
import subprocess
import sys

def git(*args, check=False):
    proc = subprocess.run(('git',) + args, capture_output=True, text=True)
    if check and proc.returncode != 0:
        sys.exit('git %s failed: %s' % (' '.join(args), proc.stderr.strip()))
    return proc


def default_base():
    """The branch tip before this sync's merge, so the range covers merge + reverts.

    After merging, merge-base(HEAD, upstream/master) is the upstream tip, which would
    hide the merge itself. The newest merge commit's first parent is what we want.
    """
    merge = git('rev-list', '--min-parents=2', '-n', '1', 'HEAD').stdout.strip()
    if merge:
        base = git('rev-parse', merge + '^1').stdout.strip()
        if base:
            return base
    base = git('merge-base', 'HEAD', 'upstream/master').stdout.strip()
    if not base:
        sys.exit('cannot find a base commit; pass one explicitly')
    return base


def main():
    base = sys.argv[1] if len(sys.argv) > 1 and sys.argv[1] else default_base()
    problems = []

    changed = [f for f in git('diff', '--name-only', '--diff-filter=d', '%s..HEAD' % base,
                              '--', '*.json').stdout.splitlines() if f]
    # Editor/tool config folders hold JSONC (comments), not strict JSON: skip them.
    skipped = [f for f in changed if any(part.startswith('.') for part in f.split('/')[:-1])]
    parsed = [f for f in changed if f not in skipped]
    for path in parsed:
        if not os.path.exists(path):
            continue
        try:
            with open(path, encoding='utf-8') as handle:
                json.load(handle)
        except Exception as error:  # noqa: BLE001 - report anything json.load raises
            first = str(error).splitlines()[0] if str(error) else error.__class__.__name__
            problems.append('json: %s: %s' % (path, first))

    markers = []
    for line in git('grep', '-n', '-E', '^(<<<<<<<|>>>>>>>)').stdout.splitlines():
        markers.append(line)
    problems.extend('conflict marker: %s' % m for m in markers[:20])

    dirty = [line for line in git('status', '--porcelain', '--untracked-files=no').stdout.splitlines() if line]
    problems.extend('uncommitted: %s' % d for d in dirty[:20])

    if git('rev-parse', '-q', '--verify', 'MERGE_HEAD').returncode == 0:
        problems.append('a merge is still in progress (MERGE_HEAD exists)')

    print('range:   %s..HEAD' % base[:12])
    print('json:    %d changed file(s) parsed, %d skipped (dot-folders)' % (len(parsed), len(skipped)))
    print('markers: %d' % len(markers))
    print('tree:    %s' % ('clean' if not dirty else '%d change(s)' % len(dirty)))

    if problems:
        print('\nFAILED:')
        for problem in problems:
            print('  - %s' % problem)
        return 1

    print('\nOK')
    return 0


if __name__ == '__main__':
    sys.exit(main())
