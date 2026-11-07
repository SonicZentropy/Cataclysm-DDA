#!/usr/bin/env python3
"""Find stale conflict resolutions recorded by git rerere in .git/rr-cache.

rerere records every conflicted hunk (.git/rr-cache/<hash>/preimage) together
with the resolution that was committed (.git/rr-cache/<hash>/postimage), and
silently replays that resolution whenever the same conflict text shows up
again.  When the content drifts away from a resolution -- the classic case in
this fork is the 2026-06 "de-charge" reverts, later reconciled back to
upstream's count-based items -- the cached answer becomes a landmine: it will
quietly re-insert the very values that were removed.

Two checks are reported:

  stale    A line matching a needle (default: "charges") survives in the
           postimage but exists nowhere under data/ or mods/ any more.  This
           is provable, so it is what --apply deletes.
  suspect  Optional (--suspect).  Every needle line still exists somewhere, but
           not in the file the entry most likely came from (best content match
           among the files defining the entry's ids).  Noisy by design: the
           file guess is a heuristic.  For manual review only.

Example usages:

    # report (exit status 1 when stale entries were found)
    %(prog)s

    # delete the provably stale entries
    %(prog)s --apply

    # look for another reverted value instead
    %(prog)s --needle '"stackable"' --needle '"charges"'

    # run before an upstream merge
    %(prog)s --apply || true
"""

import argparse
import os
import re
import shutil
import sys

DEFAULT_NEEDLES = ('"charges"',)
SCAN_DIRS = ('data', 'mods')
ID_RE = re.compile(r'"(?:id|result)":\s*"([^"]+)"')
WS_RE = re.compile(r'\s+')


def normalize(line):
    """Collapse whitespace so formatted/unformatted JSON compares equal."""
    return WS_RE.sub(' ', line.strip())


def repo_root(path):
    root = os.path.abspath(path)
    while True:
        if os.path.isdir(os.path.join(root, '.git')):
            return root
        parent = os.path.dirname(root)
        if parent == root:
            sys.exit('error: no .git directory found above %s' % path)
        root = parent


def json_files(root):
    for scan in SCAN_DIRS:
        scan_root = os.path.join(root, scan)
        if not os.path.isdir(scan_root):
            continue
        for dirpath, dirnames, filenames in os.walk(scan_root):
            dirnames[:] = [d for d in dirnames if d not in ('.git', 'node_modules')]
            for name in filenames:
                if name.endswith('.json'):
                    yield os.path.join(dirpath, name)


def read(path):
    try:
        with open(path, encoding='utf-8', errors='ignore') as f:
            return f.read()
    except OSError:
        return ''


def build_indexes(root):
    """Return (all normalized lines in the tree, id -> [file, ...])."""
    everything = set()
    by_id = {}
    for path in json_files(root):
        lines = [normalize(line) for line in read(path).splitlines()]
        everything.update(lines)
        for obj_id in set(ID_RE.findall('\n'.join(lines))):
            paths = by_id.setdefault(obj_id, [])
            if len(paths) < 5:
                paths.append(path)
    return everything, by_id


def likely_file(postimage, by_id, scored_cache):
    """Best content match among files that define any of the entry's ids."""
    lines = [normalize(line) for line in postimage.splitlines()]
    candidates = []
    seen = set()
    for obj_id in ID_RE.findall(postimage)[:6]:
        for path in by_id.get(obj_id, []):
            if path not in seen:
                seen.add(path)
                candidates.append(path)
    if not candidates:
        return None, None
    scores = []
    for path in candidates:
        if path not in scored_cache:
            existing = set(normalize(line) for line in read(path).splitlines())
            scored_cache[path] = (sum(1 for line in lines if line in existing), existing)
        scores.append((scored_cache[path][0], path))
    scores.sort(reverse=True)
    if scores[0][0] == 0:
        return None, None
    if len(scores) > 1 and scores[1][0] == scores[0][0]:
        return None, scores[0][1]  # ambiguous
    return scores[0][1], None


def main():
    parser = argparse.ArgumentParser(
        description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument('--repo', default='.',
                        help='path inside the repository (default: .)')
    parser.add_argument('--needle', action='append', metavar='TEXT',
                        help='line substring to verify (repeatable, default: %s)'
                             % DEFAULT_NEEDLES[0])
    parser.add_argument('--apply', action='store_true',
                        help='delete the stale entries instead of only reporting them')
    parser.add_argument('--with-suspect', action='store_true',
                        help='with --apply, also delete the suspect entries')
    parser.add_argument('--suspect', action='store_true',
                        help='also run the (noisier) suspect check: needle lines that '
                             'still exist, but not in the file the entry came from')
    parser.add_argument('-v', '--verbose', action='store_true',
                        help='also list entries that look fine')
    args = parser.parse_args()

    needles = tuple(args.needle) if args.needle else DEFAULT_NEEDLES
    root = repo_root(args.repo)
    cache = os.path.join(root, '.git', 'rr-cache')
    if not os.path.isdir(cache):
        print('no rr-cache at %s' % cache)
        return 0

    everything, by_id = build_indexes(root)
    scored_cache = {}
    entries = sorted(d for d in os.listdir(cache)
                     if os.path.isdir(os.path.join(cache, d)))

    checked = 0
    stale = []
    suspect = []
    for entry in entries:
        postimage = read(os.path.join(cache, entry, 'postimage'))
        if not postimage:
            continue  # preimage-only: conflict recorded, resolution never made
        hits = [line for line in postimage.splitlines()
                if any(needle in line for needle in needles)]
        if not hits:
            if args.verbose:
                print('ok      %s (no needle)' % entry[:12])
            continue
        checked += 1

        gone = [line for line in hits if normalize(line) not in everything]
        if gone:
            stale.append((entry, None, gone, len(hits)))
            continue
        if not args.suspect:
            if args.verbose:
                print('ok      %s' % entry[:12])
            continue

        path, ambiguous = likely_file(postimage, by_id, scored_cache)
        if path is None:
            suspect.append((entry, ambiguous, hits, len(hits)))
            continue
        existing = scored_cache[path][1]
        missing = [line for line in hits if normalize(line) not in existing]
        if missing:
            suspect.append((entry, path, missing, len(hits)))
        elif args.verbose:
            print('ok      %s %s' % (entry[:12], os.path.relpath(path, root)))

    for entry, path, missing, total in stale:
        print('stale   %s  (%d of %d needle line(s) exist nowhere in the tree)'
              % (entry[:12], len(missing), total))
        for line in missing[:3]:
            print('          %s' % normalize(line)[:120])
        if len(missing) > 3:
            print('          ... and %d more' % (len(missing) - 3))

    for entry, path, missing, total in suspect:
        where = os.path.relpath(path, root) if path else 'file not determined'
        print('suspect %s %s  (%d of %d needle line(s) absent from that file)'
              % (entry[:12], where, len(missing), total))
        for line in missing[:2]:
            print('          %s' % normalize(line)[:120])

    doomed = [entry for entry, _path, _missing, _total in stale]
    if args.with_suspect:
        doomed += [entry for entry, _path, _missing, _total in suspect]

    if args.apply:
        for entry in doomed:
            shutil.rmtree(os.path.join(cache, entry))
        print('\nremoved %d of %d entries, %d left'
              % (len(doomed), len(entries), len(entries) - len(doomed)))
    else:
        print('\n%d entr%s checked, %d stale, %d suspect, %d total'
              % (checked, 'y' if checked == 1 else 'ies', len(stale),
                 len(suspect), len(entries)))
        if doomed:
            print('re-run with --apply%s to remove %d entr%s'
                  % (' --with-suspect' if args.with_suspect else '', len(doomed),
                     'y' if len(doomed) == 1 else 'ies'))

    return 1 if doomed else 0


if __name__ == '__main__':
    sys.exit(main())
