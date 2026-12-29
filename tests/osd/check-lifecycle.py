#!/usr/bin/env python3
"""Validate frame samples from the real OSD's layer-surface lifecycle."""
import json
import sys

line = sys.stdin.read()
points = json.loads(line[line.index('['):])
events = {p['event']: i for i, p in enumerate(points) if p['event']}
start, hide, reopen, retrigger = (events[e] for e in ('open', 'hide', 'reopen', 'retrigger'))
print('OSD_REVEAL_FRAMES', [round(p['progress'], 3) for p in points])
for i in events.values():
    p = points[i]
    assert abs(p['after'] - p['progress']) < .005, p
assert points[start]['loaded'] and points[start]['progress'] < .005
enter = points[start:hide]
assert sum(.001 < p['progress'] < .999 for p in enter) >= 3, enter
assert all(p['loaded'] for p in enter)
assert points[hide]['progress'] > .98
assert all(p['loaded'] and not p['open'] for p in points[hide:reopen]), points[hide:reopen]
assert .001 < points[reopen]['progress'] < .999, points[reopen]
assert all(p['loaded'] for p in points[reopen:retrigger])
exit_point = next(i for i in range(retrigger+1, len(points)) if not points[i]['open'])
assert points[exit_point]['elapsed'] >= 480, points[exit_point]
assert points[exit_point]['loaded'], points[exit_point]
exit_frames = points[exit_point:]
assert sum(.001 < p['progress'] < .999 and p['loaded'] for p in exit_frames) >= 3, exit_frames
assert points[-1]['progress'] == 0 and not points[-1]['loaded'], points[-1]
assert all(p['loaded'] for p in points[reopen:exit_point])
print('QA_OSD_LIFECYCLE_PASS')
