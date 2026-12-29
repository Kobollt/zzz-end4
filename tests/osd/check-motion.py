#!/usr/bin/env python3
"""Check actual sampled QML frame values and geometry, not an animation model."""
import json
import sys

line = sys.stdin.read()
data = json.loads(line[line.index('{'):])
points = data['history']
values = [p['painted'] for p in points]
print('METER_ANIMATION_VALUES', [round(v, 3) for v in values])
assert data['noJump'], data
assert len(values) == 24 and len({round(v, 3) for v in values}) > 7, values
assert abs(values[0] - .42) < .001 and abs(values[10] - .9) < .02 and abs(values[-1] - .65) < .002, values
assert all(0 <= v <= 1 for v in values), values
assert all(values[i] <= values[i + 1] + .01 for i in range(10)), values
assert all(abs(p['fill'] - p['width'] * p['painted']) < .001 for p in points), points
# Before another target arrives the animation is monotone and cannot overshoot.
for a, b in zip(points, points[1:]):
    if a['target'] == b['target']:
        assert abs(b['painted'] - b['target']) <= abs(a['painted'] - a['target']) + .002, (a, b)
        assert (a['painted'] - a['target']) * (b['painted'] - b['target']) >= -.00001, (a, b)
