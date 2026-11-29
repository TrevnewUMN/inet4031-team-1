# Criterion 2: node drill #2 (2026-11-29) - PASSED

Same drill as #1 (`scripts/node-drill.sh 2`, `k6/drill.js`), after one change: nginx now gives up on a Flask connection after 1 s and retries on a new connection (up to 6 tries), which kube-proxy sends to a random Flask pod. See `manifests/nginx-cm0-configmap.yaml`.
Files: `drill-2-before.txt`, `drill-2-times.txt`, `drill-2-watch.txt` (nodes, pods and PDBs every 15 s), `drill-2-k6.txt`.

## Times

| Event | Time |
| --- | --- |
| k6 started | 13:24:21 |
| `k3d node stop k3d-team1-agent-0` | **13:25:21** |
| `k3d node start k3d-team1-agent-0` | **13:28:52** (down 3 min 31 s) |
| k6 finished | 13:31:21 |

Placement before the stop: db on agent-1; Flask on agent-0 and agent-1 (same as drill #1); nginx on agent-1 and server-0.

## Results

| Traffic | Drill #1 failed | Drill #2 failed | Threshold |
| --- | --- | --- | --- |
| `/health`, 5 req/s | 6.41% | **0.57%** | `< 1%` **passed** |
| `/api/incidents`, 1 req/s (not part of the criterion) | 50.36% | 50.12% | none |

After the start, all 3 nodes returned to `Ready` and the Flask pod on agent-0 restarted by itself.

## What this shows

- The nginx retry removed most of the failures caused by the ~1 minute Kubernetes needs to mark a stopped node `NotReady`.
- `/api/incidents` is unchanged because CoreDNS (one replica, on agent-0) was down for the whole drill. Fixing it needs a CoreDNS change, not an app change.

## Known limits

- **nginx placement:** before this drill we moved the nginx pod off agent-0 (cordon, delete pod, uncordon) so we tested one change at a time. The k3d load balancer in front of nginx has no retry we control, so an nginx pod on the stopped node would still cause timeouts. Possible fix to test next: `externalTrafficPolicy: Local` on the nginx Service, or a third nginx replica (track cap is 3).
- **CoreDNS** is a single point of failure for any request that needs a DNS lookup.
