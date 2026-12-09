# Memory budget (criterion 5)

Track rule: memory **limits** of everything we added or scaled must stay under **768Mi** beyond the baseline. `maxReplicas` must be capped (Flask 4, nginx 3).

## Baseline (before the capstone)
- Flask: 3 replicas, limit 256Mi each
- nginx: 1 replica, **no limit**
- db: 1 replica (not scaled, not counted)

## What we added or scaled (worst case, using limits)

| Item | Calculation | Memory |
| --- | --- | --- |
| Flask: HPA maxReplicas 4 (1 more than baseline 3) | 1 x 256Mi | 256Mi |
| nginx: 2 replicas, now with a 64Mi limit (counted in full, since it had no limit before) | 2 x 64Mi | 128Mi |
| One debug pod at a time | 1 x 64Mi | 64Mi |
| **Total** | 256 + 128 + 64 | **448Mi of 768Mi** |
| Spare | 768Mi − 448Mi | 320Mi |

## Caps
- Flask HPA: `maxReplicas: 4` (file: `manifests/flask-hpa.yaml`) ✓ track cap 4
- nginx: fixed 2 replicas, no autoscaler ✓ track cap 3

## Real usage (measured)
From `evidence/hpa-created.txt` (`kubectl top pods`): each Flask pod used about 25Mi (24–27Mi across 3 pods) of its 128Mi request.
That is about 20% of the request and about 10% of the 256Mi limit, so the worst-case total of 448Mi overstates what the cluster actually uses. Even if every pod hit its limit at once, we would still have 320Mi spare.

## What-if
If we add a 2nd CoreDNS replica to fix the single point of failure (limit 170Mi), the total becomes 448 + 170 = **618Mi of 768Mi**. Still under: yes, with 150Mi spare.
