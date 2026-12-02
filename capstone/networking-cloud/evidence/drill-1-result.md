# Criterion 2: node drill #1 (2026-11-29) - FAILED the 1% threshold

Script: `scripts/node-drill.sh`, k6 script: `k6/drill.js`.
Files: `drill-1-before.txt`, `drill-1-times.txt`, `drill-1-watch.txt` (nodes and pods every 15 s), `drill-1-k6.txt`.

## Times

| Event | Time |
| --- | --- |
| k6 started | 13:08:48 |
| `k3d node stop k3d-team1-agent-0` | **13:09:48** |
| `k3d node start k3d-team1-agent-0` | **13:13:18** (down 3 min 30 s) |
| k6 finished | 13:15:48 |

Before the drill: db on agent-1 (not stopped). Flask had 2 pods (agent-0, agent-1), nginx 2 pods (agent-1, server-0).

## Results

| Traffic | Failed | Threshold |
| --- | --- | --- |
| `/health`, 5 req/s | **6.41%** | `< 1%` **failed** |
| `/api/incidents`, 1 req/s (measured separately, not part of the criterion) | **50.36%** | none |
| All requests | 343 of 2,505 (13.69%), p90 9.99 s, max 10 s (our k6 timeout) | |

## Why `/health` failed

- agent-0 was still shown as `Ready` at 13:10:35, about 47 s after it stopped, and `NotReady` only on the next samples (see `drill-1-watch.txt`). Kubernetes waits a grace period before it decides a node is dead.
- Until then, the Flask pod on agent-0 stayed in the `flask` Service, so kube-proxy kept sending about half of nginx's connections to a pod that could not answer. Those requests hung until k6's 10 s timeout.
- Readiness probes cannot help here: the kubelet that runs them was on the stopped node.
- Check: 6.41% of about 2,100 `/health` requests is about 135, which is half of 5 req/s for about 54 s, matching the detection delay.

## Why `/api/incidents` failed half the time

- `coredns` (cluster DNS) has **one replica, and it was on agent-0**. Flask opens a new database connection for every `/api/incidents` request, which needs a DNS lookup of `db`. With DNS gone for the whole 3.5 minutes, those requests failed. `/health` does not touch the database, so DNS did not affect it.
- This is a single point of failure outside our app that the ADR did not list.

## Next

1. Make nginx retry a request on another Flask pod when a connection does not open within 1 s (GET requests only), then run the drill again.
2. Decide on CoreDNS (for example, a second replica on another node) and record it as a finding either way.
